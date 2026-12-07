import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import 'link_mapping.dart';

/// The server's [LinkStore] on the `link` table, for the links of one
/// account. Saves record the client that saved them.
///
/// Every write runs in a transaction that first takes one advisory lock.
/// So writes run one at a time, and row ids commit in the order they were
/// given out: a [feed] cursor never skips a row that commits later.
class PostgresLinkStore implements LinkStore {
  PostgresLinkStore(
    this._session, {
    required this.accountId,
    required this.clientId,
  });

  final Session _session;

  /// Whose links this store reads and writes.
  final UuidValue accountId;

  /// The client that saves through this store.
  final UuidValue clientId;

  /// The advisory lock key for writes to the `link` table ("Atod").
  static const _writeLock = 0x41746f64;

  Future<T> _write<T>(Future<T> Function(Transaction transaction) body) =>
      _session.db.transaction((transaction) async {
        await _session.db.unsafeExecute(
          'SELECT pg_advisory_xact_lock($_writeLock)',
          transaction: transaction,
        );
        return body(transaction);
      });

  @override
  Future<SaveResult> save(Link link) async => (await saveAll([link])).single;

  /// Saves [links] in one transaction and returns one result for each, in
  /// order. A later link with the key of an earlier one is a duplicate.
  Future<List<SaveResult>> saveAll(List<Link> links) =>
      _write((transaction) async {
        final results = <SaveResult>[];
        for (final link in links) {
          final stored = await _findRow(link.normalizedUrl, transaction);
          if (stored != null) {
            results.add(SaveResult(link: stored.toLink(), created: false));
          } else {
            await LinkRow.db.insertRow(
              _session,
              link.toRow(accountId: accountId, clientId: clientId),
              transaction: transaction,
            );
            results.add(SaveResult(link: link, created: true));
          }
        }
        return results;
      });

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) async {
    if (limit != null && limit < 0) {
      throw ArgumentError.value(limit, 'limit', 'must not be negative');
    }
    // Order by the code units of the normalized url (COLLATE "C"), as
    // compareForList does, whatever the collation of the database.
    final ids = await _session.db.unsafeQuery(
      'SELECT id FROM link WHERE "accountId" = @account '
      '${includeArchived ? '' : 'AND "archivedAt" IS NULL '}'
      'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC '
      '${limit == null ? '' : 'LIMIT @limit'}',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'limit': ?limit,
      }),
    );
    final order = [for (final row in ids) row.first! as int];
    if (order.isEmpty) return List.unmodifiable(const <Link>[]);
    final rows = await LinkRow.db.find(
      _session,
      where: (t) => t.id.inSet(order.toSet()),
    );
    final byId = {for (final row in rows) row.id!: row};
    return List.unmodifiable([for (final id in order) byId[id]!.toLink()]);
  }

  /// Returns up to [limit] rows of the account stored after the row with id
  /// [afterId], oldest first.
  Future<List<LinkRow>> feed({required int afterId, required int limit}) =>
      LinkRow.db.find(
        _session,
        where: (t) => (t.id > afterId) & t.accountId.equals(accountId),
        orderBy: (t) => t.id,
        limit: limit,
      );

  /// The highest id the `link` table has given out, to any account, or 0 if
  /// none.
  ///
  /// It reads the id sequence, so it stays right after deletes.
  Future<int> lastIssuedId() async {
    final result = await _session.db.unsafeQuery(
      "SELECT CASE WHEN is_called THEN last_value ELSE 0 END "
      "FROM link_id_seq",
    );
    return result.first.first! as int;
  }

  @override
  Future<Link?> find(String normalizedUrl) async =>
      (await _findRow(normalizedUrl, null))?.toLink();

  @override
  Future<void> update(Link link) => _write((transaction) async {
    final stored = await _findRow(link.normalizedUrl, transaction);
    if (stored == null) throw LinkNotFoundException(link.normalizedUrl);
    await LinkRow.db.updateRow(
      _session,
      link.toRow(accountId: accountId, clientId: stored.clientId)
        ..id = stored.id,
      transaction: transaction,
    );
  });

  @override
  Future<bool> delete(String normalizedUrl) => _write((transaction) async {
    final deleted = await LinkRow.db.deleteWhere(
      _session,
      where: (t) =>
          t.accountId.equals(accountId) & t.normalizedUrl.equals(normalizedUrl),
      transaction: transaction,
    );
    return deleted.isNotEmpty;
  });

  Future<LinkRow?> _findRow(String normalizedUrl, Transaction? transaction) =>
      LinkRow.db.findFirstRow(
        _session,
        where: (t) =>
            t.accountId.equals(accountId) &
            t.normalizedUrl.equals(normalizedUrl),
        transaction: transaction,
      );
}
