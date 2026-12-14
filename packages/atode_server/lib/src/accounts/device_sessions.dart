import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import '../handoff/mcp_clients.dart';
import 'accounts.dart';

/// How long an access token works after it was issued (GH54-AC4).
const accessLifetime = Duration(hours: 1);

/// How long a credential works after its last use (GH54-AC8, AC14, AC20).
/// The owner's rule: not used in a month, signed out.
const idleLimit = Duration(days: 30);

/// How long after a rotation the refresh token before it still rotates
/// (GH54-AC7): a client that did not get the answer of its call tries
/// again with the same token.
const refreshGrace = Duration(seconds: 60);

/// A new token pair. Show it once: only the hashes are stored.
typedef IssuedTokens = ({String accessToken, String refreshToken});

/// What [DeviceSessions.start] did with an `atode_` token: a new pair, or
/// [keep] for the server's own token, which is not traded, or neither for a
/// token the server refuses.
typedef StartResult = ({IssuedTokens? tokens, bool keep});

/// Whether a credential with the last use [lastUsedAt] is idle at [now].
bool isIdle(DateTime lastUsedAt, DateTime now) =>
    now.difference(lastUsedAt) >= idleLimit;

/// The sessions of signed-in devices (GH-54): a short access token and a
/// refresh token that rotates.
///
/// One row holds one device. No row has an expiry time, and nothing is put
/// on a denylist: a token works while its row exists, holds its hash, and
/// was used inside [idleLimit].
class DeviceSessions {
  DeviceSessions(this._session, {Random? random})
    : _random = random; // ignore: prefer_initializing_formals

  final Session _session;
  final Random? _random;

  /// Trades the `atode_` token [deviceToken] for the first pair of its
  /// client (GH54-AC1). The `atode_` token is deleted (GH54-AC2).
  ///
  /// The server's own token, which a client got at start (`seedHash`), is
  /// not traded: the deploy checks use it. Then `keep` is true.
  ///
  /// Both are null and false when the token is unknown, revoked, idle, or
  /// on a revoked client.
  Future<StartResult> start(String deviceToken, {DateTime? now}) {
    final time = now ?? DateTime.now().toUtc();
    const refused = (tokens: null, keep: false);
    final hash = hashToken(deviceToken);
    return _session.db.transaction((transaction) async {
      final row = await ApiTokenRow.db.findFirstRow(
        _session,
        where: (t) => t.tokenHash.equals(hash),
        include: ApiTokenRow.include(client: ClientRow.include()),
        transaction: transaction,
      );
      final client = row?.client;
      if (row == null || client == null) return refused;
      if (row.revokedAt != null || client.revokedAt != null) return refused;
      if (client.seedHash == hash) return (tokens: null, keep: true);
      if (isIdle(row.lastUsedAt ?? row.createdAt, time)) return refused;
      // The delete takes the row, so two trades of one token cannot both
      // get a pair.
      final taken = await ApiTokenRow.db.deleteWhere(
        _session,
        where: (t) => t.id.equals(row.id) & t.tokenHash.equals(hash),
        transaction: transaction,
      );
      if (taken.isEmpty) return refused;
      await DeviceSessionRow.db.deleteWhere(
        _session,
        where: (t) => t.clientId.equals(row.clientId),
        transaction: transaction,
      );
      final id = const Uuid().v4obj();
      final tokens = _newPair(id);
      await DeviceSessionRow.db.insertRow(
        _session,
        DeviceSessionRow(
          id: id,
          clientId: row.clientId,
          refreshHash: hashToken(tokens.refreshToken),
          accessHash: hashToken(tokens.accessToken),
          accessIssuedAt: time,
          createdAt: time,
          lastUsedAt: time,
        ),
        transaction: transaction,
      );
      return (tokens: tokens, keep: false);
    });
  }

  /// Starts the session of the client [clientId] after a sign-in through
  /// the browser hand-off (GH-53), and returns its first pair. A session
  /// that the client has is deleted.
  Future<IssuedTokens> issue(
    UuidValue clientId, {
    required Transaction transaction,
    DateTime? now,
    bool mcp = false,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    await DeviceSessionRow.db.deleteWhere(
      _session,
      where: (t) => t.clientId.equals(clientId),
      transaction: transaction,
    );
    final id = const Uuid().v4obj();
    final tokens = _newPair(id, mcp: mcp);
    await DeviceSessionRow.db.insertRow(
      _session,
      DeviceSessionRow(
        id: id,
        clientId: clientId,
        refreshHash: hashToken(tokens.refreshToken),
        accessHash: hashToken(tokens.accessToken),
        accessIssuedAt: time,
        createdAt: time,
        lastUsedAt: time,
      ),
      transaction: transaction,
    );
    return tokens;
  }

  /// Trades [refreshToken] for the next pair of its session (GH54-AC5).
  /// The pair before stops working.
  ///
  /// The token before the current one rotates again for [refreshGrace]
  /// after its rotation (GH54-AC7). Any other token of a session that
  /// exists is a reuse: the session is deleted and its client is revoked
  /// (GH54-AC6).
  ///
  /// Returns null when the server refuses the token.
  Future<IssuedTokens?> refresh(
    String refreshToken, {
    DateTime? now,
    String? mcpClientId,
  }) async {
    final mcp = mcpClientId != null;
    final id = mcp
        ? mcpRefreshTokenSessionId(refreshToken)
        : refreshTokenSessionId(refreshToken);
    if (id == null) return null;
    final time = now ?? DateTime.now().toUtc();
    final presented = hashToken(refreshToken);
    final sessionId = UuidValue.fromString(id);
    final tokens = _newPair(sessionId, mcp: mcp);
    return _session.db.transaction((transaction) async {
      final found = await DeviceSessionRow.db.findById(
        _session,
        sessionId,
        include: DeviceSessionRow.include(client: ClientRow.include()),
        transaction: transaction,
      );
      if (found == null) return null;
      // A token of one kind does nothing to a session of the other kind,
      // and an MCP token works only for the MCP client that got it
      // (GH51-AC17).
      final client = found.client;
      if ((client?.kind == mcpClientKind) != mcp ||
          (mcp && client?.oauthClientId != mcpClientId)) {
        return null;
      }
      if (isIdle(found.lastUsedAt, time)) {
        await DeviceSessionRow.db.deleteRow(
          _session,
          found,
          transaction: transaction,
        );
        return null;
      }
      final parameters = {
        'id': id,
        'presented': presented,
        'refresh': hashToken(tokens.refreshToken),
        'access': hashToken(tokens.accessToken),
        'now': time,
      };
      // Each update names the hash it replaces, so of two calls with one
      // token only one rotates the current token.
      final rotated = await _session.db.unsafeExecute(
        'UPDATE device_session SET "previousRefreshHash" = "refreshHash", '
        '"rotatedAt" = @now, "refreshHash" = @refresh, '
        '"accessHash" = @access, "accessIssuedAt" = @now, '
        '"lastUsedAt" = @now '
        'WHERE id = @id::uuid AND "refreshHash" = @presented',
        parameters: QueryParameters.named(parameters),
        transaction: transaction,
      );
      if (rotated == 1) return tokens;
      final again = await _session.db.unsafeExecute(
        'UPDATE device_session SET "refreshHash" = @refresh, '
        '"accessHash" = @access, "accessIssuedAt" = @now, '
        '"lastUsedAt" = @now '
        'WHERE id = @id::uuid AND "previousRefreshHash" = @presented '
        'AND "rotatedAt" > @limit',
        parameters: QueryParameters.named({
          ...parameters,
          'limit': time.subtract(refreshGrace),
        }),
        transaction: transaction,
      );
      if (again == 1) return tokens;
      // A reuse. The revoke deletes the session and every token.
      await Accounts(_session)
          .revokeClientRow(found.clientId, now: time, transaction: transaction);
      return null;
    });
  }

  /// Returns the owner of [accessToken], or null when the token is
  /// unknown, older than [accessLifetime], idle, or on a revoked client.
  ///
  /// Records the use in `lastUsedAt`, at most once each
  /// [Accounts.lastUsedPrecision].
  Future<TokenOwner?> authenticate(
    String accessToken, {
    DateTime? now,
    bool mcp = false,
  }) async {
    final formed = mcp
        ? looksLikeMcpAccessToken(accessToken)
        : looksLikeAccessToken(accessToken);
    if (!formed) return null;
    final row = await DeviceSessionRow.db.findFirstRow(
      _session,
      where: (t) => t.accessHash.equals(hashToken(accessToken)),
      include: DeviceSessionRow.include(client: ClientRow.include()),
    );
    final client = row?.client;
    if (row == null || client == null || client.revokedAt != null) return null;
    // An MCP session works only on /mcp, and no other session works there
    // (GH51-AC15).
    if ((client.kind == mcpClientKind) != mcp) return null;
    final time = now ?? DateTime.now().toUtc();
    if (time.difference(row.accessIssuedAt) >= accessLifetime) return null;
    if (isIdle(row.lastUsedAt, time)) return null;
    if (time.difference(row.lastUsedAt) >= Accounts.lastUsedPrecision) {
      await DeviceSessionRow.db.updateRow(
        _session,
        row.copyWith(lastUsedAt: time),
        columns: (t) => [t.lastUsedAt],
      );
    }
    return (accountId: client.accountId, clientId: client.id!);
  }

  IssuedTokens _newPair(UuidValue sessionId, {bool mcp = false}) => mcp
      ? (
          accessToken: generateMcpAccessToken(random: _random),
          refreshToken: generateMcpRefreshToken(
            sessionId.uuid,
            random: _random,
          ),
        )
      : (
          accessToken: generateAccessToken(random: _random),
          refreshToken: generateRefreshToken(sessionId.uuid, random: _random),
        );
}
