import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import 'device_sessions.dart' show isIdle;

/// A new client and its token. Show the token once: only its hash is
/// stored.
typedef NewClient = ({ClientRow client, String token});

/// The account and the client that a token belongs to.
typedef TokenOwner = ({UuidValue accountId, UuidValue clientId});

/// Thrown when a client does not exist or belongs to another account.
class ClientNotFoundException implements Exception {
  const ClientNotFoundException(this.clientId);

  final UuidValue clientId;

  @override
  String toString() => 'ClientNotFoundException: no client $clientId';
}

/// Thrown when a revoked client would get a new token.
class ClientRevokedException implements Exception {
  const ClientRevokedException(this.clientId);

  final UuidValue clientId;

  @override
  String toString() => 'ClientRevokedException: client $clientId is revoked';
}

/// Accounts, clients, and API tokens (M8).
class Accounts {
  Accounts(this._session);

  final Session _session;

  /// How long `lastUsedAt` may lag behind the real last use.
  static const lastUsedPrecision = Duration(minutes: 1);

  /// The longest client label.
  static const maxLabelLength = 100;

  /// Finds the account of [githubUserId], or creates it, and stores
  /// [githubLogin] as its login.
  Future<AccountRow> findOrCreate({
    required int githubUserId,
    required String githubLogin,
    Transaction? transaction,
  }) async {
    final found = await AccountRow.db.findFirstRow(
      _session,
      where: (t) => t.githubUserId.equals(githubUserId),
      transaction: transaction,
    );
    if (found == null) {
      return AccountRow.db.insertRow(
        _session,
        AccountRow(
          githubUserId: githubUserId,
          githubLogin: githubLogin,
          createdAt: DateTime.now().toUtc(),
        ),
        transaction: transaction,
      );
    }
    if (found.githubLogin == githubLogin) return found;
    return AccountRow.db.updateRow(
      _session,
      found.copyWith(githubLogin: githubLogin),
      transaction: transaction,
    );
  }

  /// Creates a client of [accountId] with [label] and its first token.
  ///
  /// Throws [ArgumentError] when [label] is empty or longer than
  /// [maxLabelLength] characters.
  Future<NewClient> createClient(
    UuidValue accountId,
    String label, {
    Transaction? transaction,
  }) {
    final clean = label.trim();
    if (clean.isEmpty || clean.length > maxLabelLength) {
      throw ArgumentError.value(
        label,
        'label',
        'must have 1 to $maxLabelLength characters',
      );
    }
    Future<NewClient> body(Transaction transaction) async {
      final client = await ClientRow.db.insertRow(
        _session,
        ClientRow(
          accountId: accountId,
          label: clean,
          createdAt: DateTime.now().toUtc(),
        ),
        transaction: transaction,
      );
      final token = await _issueToken(client.id!, transaction);
      return (client: client, token: token);
    }

    return transaction == null
        ? _session.db.transaction(body)
        : body(transaction);
  }

  /// The client of a sign-in through the browser hand-off (GH53-AC27): a
  /// new client of [accountId], or, when the installation
  /// [installationId] of the same [kind] signed in before, its client
  /// again, with its older tokens and session deleted.
  ///
  /// It issues no token: the caller starts a device session for it.
  Future<ClientRow> signInClient(
    UuidValue accountId, {
    required String kind,
    required String label,
    required String? installationId,
    required String method,
    required DateTime now,
    required Transaction transaction,
    String? oauthClientId,
  }) async {
    if (installationId != null) {
      final known = await ClientRow.db.findFirstRow(
        _session,
        where: (t) =>
            t.accountId.equals(accountId) &
            t.kind.equals(kind) &
            t.installationId.equals(installationId) &
            t.revokedAt.equals(null),
        transaction: transaction,
      );
      if (known != null) {
        await _deleteCredentials(known.id!, transaction);
        return ClientRow.db.updateRow(
          _session,
          known.copyWith(label: label, method: method),
          columns: (t) => [t.label, t.method],
          transaction: transaction,
        );
      }
    }
    return ClientRow.db.insertRow(
      _session,
      ClientRow(
        accountId: accountId,
        label: label,
        createdAt: now,
        kind: kind,
        installationId: installationId,
        method: method,
        oauthClientId: oauthClientId,
      ),
      transaction: transaction,
    );
  }

  /// Deletes every token and the device session of the client [clientId]
  /// of [accountId] and issues a new token. The old tokens stop working at
  /// once (GH54-AC13).
  ///
  /// Throws [ClientNotFoundException] when the client is not one of the
  /// account's clients, and [ClientRevokedException] when it is revoked.
  Future<NewClient> rotateToken(UuidValue accountId, UuidValue clientId) =>
      _session.db.transaction((transaction) async {
        final client = await _ownClient(accountId, clientId, transaction);
        if (client.revokedAt != null) throw ClientRevokedException(clientId);
        await _deleteCredentials(clientId, transaction);
        final token = await _issueToken(clientId, transaction);
        return (client: client, token: token);
      });

  /// Revokes the client [clientId] of [accountId]: deletes its tokens and
  /// its device session, and marks it revoked (GH54-AC12). Nothing goes on
  /// a denylist. The cleanup deletes the client row later.
  ///
  /// Throws [ClientNotFoundException] when the client is not one of the
  /// account's clients.
  Future<void> revokeClient(UuidValue accountId, UuidValue clientId) =>
      _session.db.transaction((transaction) async {
        await _ownClient(accountId, clientId, transaction);
        await revokeClientRow(
          clientId,
          now: DateTime.now().toUtc(),
          transaction: transaction,
        );
      });

  /// Revokes the client [clientId] of any account. The reuse of a refresh
  /// token comes here (GH54-AC6).
  Future<void> revokeClientRow(
    UuidValue clientId, {
    required DateTime now,
    required Transaction transaction,
  }) async {
    await _deleteCredentials(clientId, transaction);
    await _session.db.unsafeExecute(
      'UPDATE client SET "revokedAt" = @now '
      'WHERE id = @id::uuid AND "revokedAt" IS NULL',
      parameters: QueryParameters.named({'now': now, 'id': clientId.uuid}),
      transaction: transaction,
    );
  }

  /// Returns the owner of [token], or null when the token is unknown,
  /// revoked, on a revoked client, or not used for the idle limit
  /// (GH54-AC14). A token that was never used counts from its creation.
  /// The server's own token (`seedHash`) has no idle limit: the operator
  /// set it, and the deploy checks need it after a quiet month.
  ///
  /// Records the use in `lastUsedAt`, at most once each
  /// [lastUsedPrecision].
  Future<TokenOwner?> authenticateToken(String token, {DateTime? now}) async {
    final row = await ApiTokenRow.db.findFirstRow(
      _session,
      where: (t) => t.tokenHash.equals(hashToken(token)),
      include: ApiTokenRow.include(client: ClientRow.include()),
    );
    final client = row?.client;
    if (row == null || client == null) return null;
    if (row.revokedAt != null || client.revokedAt != null) return null;
    final time = now ?? DateTime.now().toUtc();
    final last = row.lastUsedAt;
    final own = client.seedHash == row.tokenHash;
    if (!own && isIdle(last ?? row.createdAt, time)) return null;
    if (last == null || time.difference(last) >= lastUsedPrecision) {
      await ApiTokenRow.db.updateRow(
        _session,
        row.copyWith(lastUsedAt: time),
        columns: (t) => [t.lastUsedAt],
      );
    }
    return (accountId: client.accountId, clientId: client.id!);
  }

  /// Stores the hash of [token] as a token of [clientId].
  Future<void> addToken(
    UuidValue clientId,
    String token, {
    required Transaction transaction,
  }) async {
    await ApiTokenRow.db.insertRow(
      _session,
      ApiTokenRow(
        tokenHash: hashToken(token),
        clientId: clientId,
        createdAt: DateTime.now().toUtc(),
      ),
      transaction: transaction,
    );
  }

  Future<String> _issueToken(
    UuidValue clientId,
    Transaction transaction,
  ) async {
    final token = generateToken();
    await addToken(clientId, token, transaction: transaction);
    return token;
  }

  Future<ClientRow> _ownClient(
    UuidValue accountId,
    UuidValue clientId,
    Transaction transaction,
  ) async {
    final client = await ClientRow.db.findFirstRow(
      _session,
      where: (t) => t.id.equals(clientId) & t.accountId.equals(accountId),
      transaction: transaction,
    );
    if (client == null) throw ClientNotFoundException(clientId);
    return client;
  }

  Future<void> _deleteCredentials(
    UuidValue clientId,
    Transaction transaction,
  ) async {
    await ApiTokenRow.db.deleteWhere(
      _session,
      where: (t) => t.clientId.equals(clientId),
      transaction: transaction,
    );
    await DeviceSessionRow.db.deleteWhere(
      _session,
      where: (t) => t.clientId.equals(clientId),
      transaction: transaction,
    );
  }
}
