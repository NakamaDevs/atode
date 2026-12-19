import 'dart:convert';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import '../auth/github_sign_in.dart' show sessionCookie;
import '../auth/public_origin.dart';
import '../exports/account_exports.dart';
import '../generated/protocol.dart';
import '../links/link_endpoint.dart' show LinkEndpoint;
import '../links/link_mapping.dart';
import '../links/postgres_link_store.dart';
import '../passkeys/passkeys.dart';
import 'account_deletion.dart' as deletion;
import 'accounts.dart';
import 'web_sessions.dart';

/// The web app's view of the signed-in account (M8-AC13 to AC16).
///
/// It reads the `atode_session` cookie, not a bearer token, so the web app
/// never holds a token in JavaScript. Every call also needs an `Origin`
/// header equal to the server's public origin.
class AccountEndpoint extends Endpoint {
  /// The cookie decides, not the authentication handler.
  @override
  bool get requireLogin => false;

  /// The GitHub login of the signed-in account.
  Future<AccountInfo> me(Session session) async {
    final web = await _webSession(session);
    final account = await AccountRow.db.findById(session, web.accountId);
    return AccountInfo(
      githubLogin: account?.githubLogin ?? '',
      displayName: account?.displayName ?? '',
      hasGitHub: account?.githubUserId != null,
      freshSignIn: isFreshSignIn(web),
    );
  }

  /// The account's passkeys, oldest first (GH53-AC15). Never a key or a
  /// credential ID.
  Future<List<PasskeyInfo>> listPasskeys(Session session) async {
    final accountId = await _accountId(session);
    final passkeys = await Passkeys(session).list(accountId);
    return [for (final passkey in passkeys) _passkeyInfo(passkey)];
  }

  /// Gives the passkey [passkeyId] the name [label].
  ///
  /// Throws [InvalidPasskeyRequest] for a bad label or a passkey of
  /// another account.
  Future<PasskeyInfo> renamePasskey(
    Session session,
    UuidValue passkeyId,
    String label,
  ) async {
    final accountId = await _accountId(session);
    try {
      return _passkeyInfo(
        await Passkeys(session).rename(accountId, passkeyId, label),
      );
    } on PasskeyRefused catch (error) {
      throw InvalidPasskeyRequest(message: _passkeyMessage(error.code));
    }
  }

  /// Deletes the passkey [passkeyId].
  ///
  /// Throws [InvalidPasskeyRequest] for the last passkey of an account
  /// that has no GitHub sign-in, or a passkey of another account.
  Future<void> deletePasskey(Session session, UuidValue passkeyId) async {
    final accountId = await _accountId(session);
    try {
      await Passkeys(session).delete(accountId, passkeyId);
    } on PasskeyRefused catch (error) {
      throw InvalidPasskeyRequest(message: _passkeyMessage(error.code));
    }
  }

  /// Makes a new recovery code and ends the old one (GH53-AC17). The
  /// server shows the code only here, once.
  Future<String> newRecoveryCode(Session session) async {
    final accountId = await _accountId(session);
    return Passkeys(session).newRecoveryCode(accountId);
  }

  /// The newest links of the account, archived ones included, newest
  /// `savedAt` first, at most [limit] (M10-AC6).
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  Future<List<LinkData>> recentLinks(Session session, int limit) async {
    final accountId = await _accountId(session);
    if (limit < 1 || limit > LinkEndpoint.maxListLimit) {
      throw InvalidListRequest(
        message:
            'The limit must be between 1 and ${LinkEndpoint.maxListLimit}, '
            'not $limit.',
      );
    }
    final links = await PostgresLinkStore.listOf(
      session,
      accountId: accountId,
      includeArchived: true,
      limit: limit,
    );
    return [for (final link in links) link.toData()];
  }

  /// The archived links of the account that are not deleted, in the order
  /// of [recentLinks], from [offset], at most [limit] (GH69-AC3).
  ///
  /// Throws [InvalidListRequest] when [offset] is below 0 or [limit] is
  /// not between 1 and [LinkEndpoint.maxListLimit].
  Future<List<LinkData>> archivedLinks(
    Session session,
    int offset,
    int limit,
  ) async {
    final accountId = await _accountId(session);
    if (offset < 0 || limit < 1 || limit > LinkEndpoint.maxListLimit) {
      throw InvalidListRequest(
        message:
            'The offset must be 0 or more, and the limit between 1 and '
            '${LinkEndpoint.maxListLimit}, not $offset and $limit.',
      );
    }
    final links = await PostgresLinkStore.listOf(
      session,
      accountId: accountId,
      includeArchived: true,
      onlyArchived: true,
      offset: offset,
      limit: limit,
    );
    return [for (final link in links) link.toData()];
  }

  /// One page of the archived links of the account that are not deleted,
  /// newest archive first, at most [limit] (GH69-AC18). A null [cursor]
  /// starts at the first page; pass the cursor of a page to read the next
  /// one. A delete between two pages skips no row.
  ///
  /// Throws [InvalidListRequest] when [cursor] is not a cursor of this
  /// method, or when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  Future<LinkPage> archivedPage(
    Session session,
    String? cursor,
    int limit,
  ) async {
    final accountId = await _accountId(session);
    if (limit < 1 || limit > LinkEndpoint.maxListLimit) {
      throw InvalidListRequest(
        message:
            'The limit must be between 1 and ${LinkEndpoint.maxListLimit}, '
            'not $limit.',
      );
    }
    final page = await PostgresLinkStore.archivedPageOf(
      session,
      accountId: accountId,
      after: cursor == null ? null : _decodeArchiveCursor(cursor),
      limit: limit,
    );
    return LinkPage(
      links: [for (final link in page.links) link.toData()],
      cursor: page.last == null ? '' : _encodeArchiveCursor(page.last!),
      hasMore: page.hasMore,
    );
  }

  /// One page of the live links of the account that match [query], as
  /// `link.find` gives it, for the search of the web app (GH99-AC1). A null
  /// [cursor] reads the first page; pass the cursor of a page to read the
  /// next one. The cursors work in `link.find` too (GH99-AC2).
  ///
  /// Throws [InvalidListRequest] when `link.find` would (GH99-AC3).
  Future<LinkStatePage> findLinks(
    Session session,
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async {
    final accountId = await _accountId(session);
    return LinkEndpoint.findIn(
      PostgresLinkStore.reader(session, accountId: accountId),
      query,
      limit,
      cursor,
    );
  }

  /// Deletes the archived links of [normalizedUrls]: each gets a tombstone
  /// that the other clients receive at their next sync (GH69-AC4). A key
  /// of a missing, live, or deleted link is skipped. Returns the deleted
  /// keys. Nothing runs SQL `DELETE`.
  ///
  /// Throws [InvalidUpdateRequest], and deletes nothing, when there are
  /// more than [LinkEndpoint.maxUpdateBatch] keys (GH69-AC5).
  Future<List<String>> deleteArchivedLinks(
    Session session,
    List<String> normalizedUrls,
  ) async {
    final accountId = await _accountId(session);
    if (normalizedUrls.length > LinkEndpoint.maxUpdateBatch) {
      throw InvalidUpdateRequest(
        message:
            'A delete takes at most ${LinkEndpoint.maxUpdateBatch} links, '
            'not ${normalizedUrls.length}.',
      );
    }
    return PostgresLinkStore.deleteArchivedOf(
      session,
      accountId: accountId,
      normalizedUrls: normalizedUrls,
      at: DateTime.now().toUtc(),
    );
  }

  /// The sessions of the account, newest first, at most [limit]
  /// (GH109-AC19). A session is the live links with one tag
  /// `session:<name>`.
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  Future<List<LinkSession>> listSessions(Session session, int limit) async {
    final accountId = await _accountId(session);
    if (limit < 1 || limit > LinkEndpoint.maxListLimit) {
      throw InvalidListRequest(
        message:
            'The limit must be between 1 and ${LinkEndpoint.maxListLimit}, '
            'not $limit.',
      );
    }
    final found = await PostgresLinkStore.sessionsOf(
      session,
      accountId: accountId,
      limit: limit,
    );
    return [
      for (final row in found)
        LinkSession(tag: row.tag, links: row.links, savedAt: row.savedAt),
    ];
  }

  /// Gives the session [tag] the name [name], in each of its links
  /// (GH109-AC20). Returns the number of links.
  ///
  /// Throws [InvalidUpdateRequest], and changes nothing, for a bad name, a
  /// name that another session has, or a session with no link.
  Future<int> renameSession(Session session, String tag, String name) async {
    final accountId = await _accountId(session);
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > _maxSessionName) {
      throw InvalidUpdateRequest(
        message: 'A name needs 1 to $_maxSessionName characters.',
      );
    }
    return _replaceSession(session, accountId, tag, '$_sessionPrefix$trimmed');
  }

  /// Removes the tag [tag] of a session from its links (GH109-AC21). The
  /// links stay. Returns their number.
  ///
  /// Throws [InvalidUpdateRequest] for a session with no link, and for a
  /// tag that is not a session.
  Future<int> removeSession(Session session, String tag) async {
    final accountId = await _accountId(session);
    return _replaceSession(session, accountId, tag, null);
  }

  Future<int> _replaceSession(
    Session session,
    UuidValue accountId,
    String from,
    String? to,
  ) async {
    final changed = from.startsWith(_sessionPrefix)
        ? await PostgresLinkStore.replaceTagOf(
            session,
            accountId: accountId,
            from: from,
            to: to,
            at: DateTime.now().toUtc(),
          )
        : 0;
    if (changed == null) {
      throw InvalidUpdateRequest(message: 'A session with this name exists.');
    }
    if (changed == 0) {
      throw InvalidUpdateRequest(message: 'The session was not found.');
    }
    return changed;
  }

  /// The account's clients, oldest first. Never a token or a hash.
  Future<List<ClientInfo>> listClients(Session session) async {
    final accountId = await _accountId(session);
    final clients = await ClientRow.db.find(
      session,
      where: (t) => t.accountId.equals(accountId),
      orderBy: (t) => t.createdAt,
    );
    if (clients.isEmpty) return const [];
    final lastUsed = await session.db.unsafeQuery(
      'SELECT "clientId"::text, max("lastUsedAt") FROM ('
      'SELECT "clientId", "lastUsedAt" FROM api_token UNION ALL '
      'SELECT "clientId", "lastUsedAt" FROM device_session) used '
      'WHERE "clientId" = ANY(@ids) GROUP BY "clientId"',
      parameters: QueryParameters.named({
        'ids': [for (final c in clients) c.id!.uuid],
      }),
    );
    final byClient = {
      for (final row in lastUsed) row[0]! as String: row[1] as DateTime?,
    };
    return [
      for (final c in clients) _info(c, lastUsedAt: byClient[c.id!.uuid]),
    ];
  }

  /// The last backup report of each client of the account that is not
  /// revoked, in the order of the clients (GH71-AC13).
  Future<List<BackupReportInfo>> listBackupReports(Session session) async {
    final accountId = await _accountId(session);
    final rows = await session.db.unsafeQuery(
      'SELECT b."clientId"::text, c."label", b."device", b."at", b."ok", '
      'b."linkCount", b."error", b."appVersion", b."name", b."receivedAt" '
      'FROM backup_report b JOIN client c ON c."id" = b."clientId" '
      'WHERE b."accountId" = @account AND c."accountId" = @account '
      'AND c."revokedAt" IS NULL ORDER BY c."createdAt", c."id"',
      parameters: QueryParameters.named({'account': accountId.uuid}),
    );
    return [
      for (final row in rows)
        BackupReportInfo(
          clientId: UuidValue.withValidation(row[0]! as String),
          clientLabel: row[1]! as String,
          device: row[2]! as String,
          at: (row[3]! as DateTime).toUtc(),
          ok: row[4]! as bool,
          linkCount: row[5]! as int,
          error: row[6] as String?,
          appVersion: row[7]! as String,
          name: row[8] as String?,
          receivedAt: (row[9]! as DateTime).toUtc(),
        ),
    ];
  }

  /// Creates a client with [label] and returns its token, once.
  Future<NewClientToken> createClient(Session session, String label) async {
    final accountId = await _accountId(session);
    try {
      final created = await Accounts(session).createClient(accountId, label);
      return NewClientToken(
        client: _info(created.client),
        token: created.token,
      );
    } on ArgumentError {
      throw InvalidClientRequest(
        message: 'A label needs 1 to ${Accounts.maxLabelLength} characters.',
      );
    }
  }

  /// Revokes every token of the client [clientId] and returns a new one,
  /// once.
  Future<NewClientToken> rotateToken(
    Session session,
    UuidValue clientId,
  ) async {
    final accountId = await _accountId(session);
    try {
      final rotated = await Accounts(session).rotateToken(accountId, clientId);
      return NewClientToken(
        client: _info(rotated.client),
        token: rotated.token,
      );
    } on ClientNotFoundException {
      throw InvalidClientRequest(message: 'Client not found.');
    } on ClientRevokedException {
      throw InvalidClientRequest(message: 'The client is revoked.');
    }
  }

  /// Revokes the client [clientId] and all its tokens.
  Future<void> revokeClient(Session session, UuidValue clientId) async {
    final accountId = await _accountId(session);
    try {
      await Accounts(session).revokeClient(accountId, clientId);
    } on ClientNotFoundException {
      throw InvalidClientRequest(message: 'Client not found.');
    }
  }

  /// Starts an export of all data of the account (GH-106), or returns the
  /// state of the one that runs. `POST /account/export` sends the file.
  ///
  /// Throws [InvalidClientRequest] when the server runs too many exports.
  Future<ExportStatus> startExport(Session session) async {
    final accountId = await _accountId(session);
    try {
      return AccountExports.current.start(accountId);
    } on ExportsBusy {
      throw InvalidClientRequest(
        message: 'The server makes other backups now. Try again in a minute.',
      );
    }
  }

  /// The state of the export of the account.
  Future<ExportStatus> exportStatus(Session session) async =>
      AccountExports.current.status(await _accountId(session));

  /// Ends this session.
  Future<void> signOut(Session session) async {
    await _accountId(session);
    await WebSessions(session).delete(_cookie(session)!);
  }

  /// Deletes the account of this session and all its data at once
  /// (`account_deletion.dart`). The person confirms with [confirmation]:
  /// the account name that [me] gives, the display name or else the
  /// GitHub login, with no space around it.
  ///
  /// Only the web session can delete: a device token cannot, so a lost
  /// token or a tool with a token cannot delete the account.
  ///
  /// Throws [FreshSignInRequired] when the session began more than
  /// [freshSignInLimit] ago (GH105-AC6), and [InvalidClientRequest] when
  /// [confirmation] is not the name, or when the account holds the server's
  /// own token.
  Future<void> deleteAccount(Session session, String confirmation) async {
    final web = await _webSession(session);
    if (!isFreshSignIn(web)) {
      throw FreshSignInRequired(
        message: 'Sign in again to delete your account.',
      );
    }
    final accountId = web.accountId;
    final account = await AccountRow.db.findById(session, accountId);
    if (account == null) {
      throw NotAuthorizedException(
        reason: AuthenticationFailureReason.unauthenticated,
      );
    }
    final name = accountName(account);
    if (name.isEmpty || confirmation.trim() != name) {
      throw InvalidClientRequest(
        message: 'Type the account name, $name, to delete the account.',
      );
    }
    final deletion.DeletionCount? count;
    try {
      count = await AccountExports.current.whileBlocked(
        accountId,
        () => deletion.deleteAccount(session, accountId),
      );
    } on deletion.AccountHasServerToken {
      throw InvalidClientRequest(
        message:
            'This account holds the server token of the operator. Remove '
            'the token from the server settings first.',
      );
    }
    // The row counts only: no account ID, no name, no address, so the log
    // keeps nothing that points to the deleted person.
    stdout.writeln(jsonEncode({'event': 'account_deleted', 'rows': count}));
  }
}

/// The account name that the web app shows and that [AccountEndpoint.
/// deleteAccount] asks for: the display name of a passkey account, or
/// else the GitHub login.
String accountName(AccountRow account) {
  final display = account.displayName ?? '';
  return display.isNotEmpty ? display : account.githubLogin ?? '';
}

PasskeyInfo _passkeyInfo(PasskeyRow passkey) => PasskeyInfo(
  id: passkey.id!,
  label: passkey.label,
  createdAt: passkey.createdAt,
  lastUsedAt: passkey.lastUsedAt,
  synced: passkey.backupState,
);

/// The start of the tag of a session, as the extension writes it (GH-109).
const _sessionPrefix = 'session:';

/// The longest name of a session, as in the extension.
const _maxSessionName = 100;

String _passkeyMessage(String code) => switch (code) {
  'bad_label' => 'A name needs 1 to $maxPasskeyLabelLength characters.',
  'last_sign_in' =>
    'This is the only way to sign in. Add another passkey or GitHub first.',
  _ => 'Passkey not found.',
};

ClientInfo _info(ClientRow client, {DateTime? lastUsedAt}) => ClientInfo(
  id: client.id!,
  label: client.label,
  createdAt: client.createdAt,
  lastUsedAt: lastUsedAt,
  revokedAt: client.revokedAt,
  kind: client.kind,
  method: client.method,
);

String? _cookie(Session session) => session.request?.headers.cookie?.cookies
    .where((c) => c.name == sessionCookie)
    .firstOrNull
    ?.value;

/// The account of [_webSession].
Future<UuidValue> _accountId(Session session) async =>
    (await _webSession(session)).accountId;

/// The session of the cookie. Throws [NotAuthorizedException] (401) when
/// the cookie or the `Origin` header is missing or wrong.
Future<WebSessionRow> _webSession(Session session) async {
  final request = session.request;
  final origin = request?.headers['origin']?.firstOrNull;
  final expected = publicOrigin(Serverpod.instance).toString();
  final value = _cookie(session);
  final row = origin == expected && value != null && value.isNotEmpty
      ? await WebSessions(session).find(value)
      : null;
  if (row == null) {
    throw NotAuthorizedException(
      reason: AuthenticationFailureReason.unauthenticated,
    );
  }
  return row;
}

const _archiveCursorPrefix = 'archived:';
final _archiveCursorBody = RegExp(r'^(0|[1-9][0-9]{0,17}):([1-9][0-9]{0,17})$');

/// The cursor of the archive page after [last]: its archive time in
/// microseconds since the epoch and its row id (GH69-AC18).
String _encodeArchiveCursor(({DateTime at, int id}) last) => base64Url
    .encode(
      utf8.encode(
        '$_archiveCursorPrefix${last.at.microsecondsSinceEpoch}:${last.id}',
      ),
    )
    .replaceAll('=', '');

({DateTime at, int id}) _decodeArchiveCursor(String cursor) {
  try {
    final text = utf8.decode(base64Url.decode(base64Url.normalize(cursor)));
    if (text.startsWith(_archiveCursorPrefix)) {
      final match = _archiveCursorBody.firstMatch(
        text.substring(_archiveCursorPrefix.length),
      );
      if (match != null) {
        return (
          at: DateTime.fromMicrosecondsSinceEpoch(
            int.parse(match[1]!),
            isUtc: true,
          ),
          id: int.parse(match[2]!),
        );
      }
    }
  } on FormatException {
    // Falls through to the refusal below.
  }
  throw InvalidListRequest(message: 'The cursor is not valid.');
}
