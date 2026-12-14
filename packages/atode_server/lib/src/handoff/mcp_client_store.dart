import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import 'mcp_clients.dart';
import 'metadata_fetcher.dart';

/// How long the server uses a metadata document before it gets it again.
const documentLifetime = Duration(hours: 1);

/// The most clients that one client address registers in
/// [registrationWindow] (GH51-AC10).
const maxRegistrations = 5;

/// The time in which [maxRegistrations] counts.
const registrationWindow = Duration(hours: 1);

/// The most registered clients with no session that the server holds.
const maxUnusedClients = 500;

/// How long a registered client with no session stays.
const unusedClientLifetime = Duration(hours: 24);

/// The MCP client of a `client_id`, or null. [limited] is true when the
/// client address started too many fetches.
typedef ClientLookup = ({OauthClientRow? client, bool limited});

/// The MCP clients that the server knows (GH-51).
class McpClients {
  McpClients(this._session, {required this.fetcher, Random? random})
    : _random = random; // ignore: prefer_initializing_formals

  final Session _session;
  final MetadataFetcher fetcher;
  final Random? _random;

  /// The client that [clientId] names, with no fetch.
  Future<OauthClientRow?> known(String clientId) => OauthClientRow.db
      .findFirstRow(_session, where: (t) => t.clientId.equals(clientId));

  /// The client that [clientId] names, for an authorize request from the
  /// client address [address] (GH51-AC4).
  ///
  /// A registered client comes from the database. A metadata document
  /// that is older than [documentLifetime] is fetched again. When the
  /// fetch fails or the document breaks a rule, there is no client.
  Future<ClientLookup> find(
    String clientId, {
    required String address,
    DateTime? now,
  }) async {
    const none = (client: null, limited: false);
    if (isDcrClientId(clientId)) {
      final row = await known(clientId);
      return (client: row?.source == 'dcr' ? row : null, limited: false);
    }
    final url = readClientIdUrl(clientId);
    if (url == null) return none;
    final time = now ?? DateTime.now().toUtc();
    final row = await known(clientId);
    final fetchedAt = row?.fetchedAt;
    if (row != null &&
        row.source == 'cimd' &&
        fetchedAt != null &&
        time.difference(fetchedAt) < documentLifetime) {
      return (client: row, limited: false);
    }
    final fetched = await fetcher.fetch(url, from: address);
    if (fetched.limited) return (client: null, limited: true);
    final info = readClientDocument(url, fetched.json);
    if (info == null) return none;
    if (row != null) {
      final updated = await OauthClientRow.db.updateRow(
        _session,
        row.copyWith(
          name: info.name,
          redirectUris: info.redirectUris,
          fetchedAt: time,
        ),
        columns: (t) => [t.name, t.redirectUris, t.fetchedAt],
      );
      return (client: updated, limited: false);
    }
    try {
      final inserted = await OauthClientRow.db.insertRow(
        _session,
        OauthClientRow(
          clientId: clientId,
          source: 'cimd',
          name: info.name,
          redirectUris: info.redirectUris,
          fetchedAt: time,
          createdAt: time,
        ),
      );
      return (client: inserted, limited: false);
    } on DatabaseException {
      // Another request stored the same client a moment ago.
      return (client: await known(clientId), limited: false);
    }
  }

  /// Stores a registered client for [info] from the client address
  /// [address] (GH51-AC9).
  ///
  /// Returns null when the address registered [maxRegistrations] clients
  /// in [registrationWindow], or the server holds [maxUnusedClients]
  /// registered clients with no session (GH51-AC10).
  Future<OauthClientRow?> register(
    McpClientInfo info, {
    required String address,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now().toUtc();
    final addressHash = hashToken('address:$address');
    return _session.db.transaction((transaction) async {
      final recent = await OauthClientRow.db.count(
        _session,
        where: (t) =>
            t.addressHash.equals(addressHash) &
            (t.createdAt > time.subtract(registrationWindow)),
        transaction: transaction,
      );
      if (recent >= maxRegistrations) return null;
      final unused = await _session.db.unsafeQuery(
        'SELECT count(*) FROM oauth_client o WHERE o.source = \'dcr\' '
        'AND NOT EXISTS (SELECT 1 FROM client c '
        'WHERE c."oauthClientId" = o."clientId")',
        transaction: transaction,
      );
      if ((unused.first[0]! as int) >= maxUnusedClients) return null;
      return OauthClientRow.db.insertRow(
        _session,
        OauthClientRow(
          clientId: newDcrClientId(random: _random),
          source: 'dcr',
          name: info.name,
          redirectUris: info.redirectUris,
          addressHash: addressHash,
          createdAt: time,
        ),
        transaction: transaction,
      );
    });
  }
}
