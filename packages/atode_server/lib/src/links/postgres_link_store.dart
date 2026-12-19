import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import 'link_mapping.dart';
import 'link_quota.dart';

/// The server's [LinkStore] on the `link` table, for the links of one
/// account. Saves record the client that saved them.
///
/// A deleted link stays as a tombstone row with `deletedAt` (M11). The
/// [LinkStore] methods do not see tombstones; [mergeAll] and [feed] do.
///
/// Every write runs in a transaction that first takes one advisory lock,
/// and gives each row it changes a new `changeSeq` from `link_id_seq`. So
/// writes run one at a time, and positions commit in the order they were
/// given out: a [feed] cursor never skips a row that commits later.
class PostgresLinkStore implements LinkStore {
  PostgresLinkStore(
    this._session, {
    required this.accountId,
    required this.clientId,
    this.maxLinks = defaultMaxLinks,
  });

  /// A store that only reads the links of [accountId], for a call of the
  /// web app, which has no client (GH-99). Do not save through it: its
  /// [clientId] is the nil UUID.
  PostgresLinkStore.reader(Session session, {required UuidValue accountId})
    : this(session, accountId: accountId, clientId: _noClient);

  static final _noClient = UuidValue.fromString(
    '00000000-0000-0000-0000-000000000000',
  );

  final Session _session;

  /// Whose links this store reads and writes.
  final UuidValue accountId;

  /// The client that saves through this store.
  final UuidValue clientId;

  /// The most live links of the account, when the account has no limit of
  /// its own in `account.maxLinks` (GH-40).
  final int maxLinks;

  /// The advisory lock key for writes to the `link` table ("Atod").
  static const _writeLock = 0x41746f64;

  Future<T> _write<T>(Future<T> Function(Transaction transaction) body) =>
      writeLockedFor(_session, accountId, body);

  /// Runs [body] as [writeLocked] does, for a write of [accountId].
  ///
  /// Throws [NotAuthorizedException], and runs nothing, when the account
  /// was deleted while this write waited for the lock (GH105-AC11).
  static Future<T> writeLockedFor<T>(
    Session session,
    UuidValue accountId,
    Future<T> Function(Transaction transaction) body,
  ) => _writeIn(session, (transaction) async {
    final account = await session.db.unsafeQuery(
      'SELECT 1 FROM account WHERE id = @account::uuid',
      parameters: QueryParameters.named({'account': accountId.uuid}),
      transaction: transaction,
    );
    if (account.isEmpty) {
      throw NotAuthorizedException(
        reason: AuthenticationFailureReason.unauthenticated,
      );
    }
    return body(transaction);
  });

  /// At most [limit] links of [accountId] with a key after [after], in the
  /// order of the key, as [transaction] sees them (GH106-AC4). [deleted]
  /// gives the tombstones, and else the live links.
  static Future<List<StoredLink>> exportPage(
    Session session, {
    required UuidValue accountId,
    required String after,
    required int limit,
    required bool deleted,
    required Transaction transaction,
  }) async {
    final ids = await session.db.unsafeQuery(
      'SELECT id FROM link WHERE "accountId" = @account::uuid '
      'AND "normalizedUrl" > @after '
      'AND "deletedAt" IS ${deleted ? 'NOT ' : ''}NULL '
      'ORDER BY "normalizedUrl" LIMIT @limit',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'after': after,
        'limit': limit,
      }),
      transaction: transaction,
    );
    if (ids.isEmpty) return const [];
    final order = [for (final row in ids) row[0]! as int];
    final rows = {
      for (final row in await LinkRow.db.find(
        session,
        where: (t) => t.id.inSet(order.toSet()),
        transaction: transaction,
      ))
        row.id!: row,
    };
    return PostgresLinkStore.reader(
      session,
      accountId: accountId,
    )._withAttributes([for (final id in order) rows[id]!], transaction);
  }

  /// Runs [body] in a transaction that holds the write lock of the `link`
  /// table. The article endpoint writes under the same lock, so a link
  /// cannot become a tombstone between its check and its write
  /// (GH-41 Decision 13). The deletion of an account takes it too (GH-105).
  static Future<T> writeLocked<T>(
    Session session,
    Future<T> Function(Transaction transaction) body,
  ) => _writeIn(session, body);

  /// Runs [body] in a transaction that holds the write lock of the `link`
  /// table.
  static Future<T> _writeIn<T>(
    Session session,
    Future<T> Function(Transaction transaction) body,
  ) {
    return session.db.transaction((transaction) async {
      await session.db.unsafeExecute(
        'SELECT pg_advisory_xact_lock($_writeLock)',
        transaction: transaction,
      );
      return body(transaction);
    });
  }

  /// The next position in the change feed. The ids of new rows come from
  /// the same sequence, so every M4 and M8 cursor stays valid.
  Future<int> _nextChangeSeq(Transaction transaction) =>
      _nextChangeSeqIn(_session, transaction);

  static Future<int> _nextChangeSeqIn(
    Session session,
    Transaction transaction,
  ) async {
    final result = await session.db.unsafeQuery(
      "SELECT nextval('link_id_seq')",
      transaction: transaction,
    );
    return result.first.first! as int;
  }

  /// Makes a tombstone at [at] of each archived live link of [accountId]
  /// whose key is in [normalizedUrls], in one transaction, and returns the
  /// keys of those links (GH69-AC4). A missing, live, or deleted link does
  /// not change. The row stays, with `deletedAt` and a new `changeSeq`, so
  /// the change feed gives the tombstone to every client. It merges like
  /// [mergeAll], and needs no client, so the web app deletes with it.
  static Future<List<String>> deleteArchivedOf(
    Session session, {
    required UuidValue accountId,
    required Iterable<String> normalizedUrls,
    required DateTime at,
  }) {
    final keys = normalizedUrls.toSet();
    if (keys.isEmpty) return Future.value(const []);
    return _writeIn(session, (transaction) async {
      final rows = await LinkRow.db.find(
        session,
        where: (t) =>
            t.accountId.equals(accountId) &
            t.normalizedUrl.inSet(keys) &
            t.deletedAt.equals(null) &
            t.archivedAt.notEquals(null),
        orderBy: (t) => t.normalizedUrl,
        transaction: transaction,
      );
      if (rows.isEmpty) return const <String>[];
      // The store gives the rows their `customAttributes` (GH-41). The
      // update below does not write that column, so a tombstone keeps it.
      final stored = await PostgresLinkStore(
        session,
        accountId: accountId,
        clientId: rows.first.clientId,
      )._withAttributes(rows, transaction);
      final deleted = <String>[];
      for (final link in stored) {
        final row = link.row;
        final current = link.toState();
        final merged = mergeLinkStates(
          current,
          current.copyWith(deletedAt: _atLeast(at, current.link.savedAt)),
        );
        if (merged == current) continue;
        await LinkRow.db.updateRow(
          session,
          merged.toRow(
            accountId: accountId,
            clientId: row.clientId,
            changeSeq: await _nextChangeSeqIn(session, transaction),
          )..id = row.id,
          transaction: transaction,
        );
        await _dropArticle(session, row.id!, transaction);
        deleted.add(row.normalizedUrl);
      }
      return deleted;
    });
  }

  /// The sessions of [accountId]: each tag `session:<name>` of its live
  /// links, archived ones included, with the number of links and the
  /// newest `savedAt` (GH109-AC19). The newest session comes first.
  static Future<List<({String tag, int links, DateTime savedAt})>> sessionsOf(
    Session session, {
    required UuidValue accountId,
    required int limit,
  }) async {
    final rows = await session.db.unsafeQuery(
      'SELECT t.tag, count(*), max(link."savedAt") FROM link '
      'CROSS JOIN LATERAL jsonb_array_elements_text(link.tags::jsonb) '
      'AS t(tag) '
      'WHERE link."accountId" = @account AND link."deletedAt" IS NULL '
      // Most links have no session, so Postgres does not expand their tags.
      "AND link.tags::text LIKE '%\"session:%' "
      "AND t.tag LIKE 'session:_%' "
      'GROUP BY t.tag '
      'ORDER BY max(link."savedAt") DESC, t.tag COLLATE "C" LIMIT @limit',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'limit': limit,
      }),
    );
    return [
      for (final row in rows)
        (
          tag: row[0]! as String,
          links: row[1]! as int,
          savedAt: (row[2]! as DateTime).toUtc(),
        ),
    ];
  }

  /// Replaces the tag [from] with [to] in each live link of [accountId], or
  /// removes it when [to] is null, in one statement (GH109-AC20, AC21).
  /// Returns the number of links, or null, and changes nothing, when a
  /// live link has the tag [to].
  ///
  /// Each link gets a new tag clock and a new `changeSeq`, so the change
  /// feed gives it to every client, and an older state does not bring the
  /// tag back. The clock is always after the stored one.
  static Future<int?> replaceTagOf(
    Session session, {
    required UuidValue accountId,
    required String from,
    required String? to,
    required DateTime at,
  }) => _writeIn(session, (transaction) async {
    const having =
        'WHERE "accountId" = @account AND "deletedAt" IS NULL '
        'AND tags::jsonb @> @has::jsonb';
    if (to != null) {
      final taken = await session.db.unsafeQuery(
        'SELECT 1 FROM link $having LIMIT 1',
        parameters: QueryParameters.named({
          'account': accountId.uuid,
          'has': jsonEncode([to]),
        }),
        transaction: transaction,
      );
      if (taken.isNotEmpty) return null;
    }
    return session.db.unsafeExecute(
      'UPDATE link SET tags = (SELECT coalesce(json_agg('
      'CASE WHEN t.tag = @from THEN @to::text ELSE t.tag END ORDER BY t.n), '
      "'[]'::json) "
      'FROM jsonb_array_elements_text(link.tags::jsonb) '
      'WITH ORDINALITY AS t(tag, n) '
      'WHERE t.tag <> @from OR @to::text IS NOT NULL), '
      '"tagsChangedAt" = greatest(@at::timestamp, '
      '"tagsChangedAt" + interval \'1 millisecond\'), '
      '"changeSeq" = nextval(\'link_id_seq\') $having',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'has': jsonEncode([from]),
        'from': from,
        'to': to,
        'at': _timestampText(at),
      }),
      transaction: transaction,
    );
  });

  Future<void> _insert(
    LinkState state,
    UuidValue client,
    Transaction transaction,
  ) async {
    final row = await LinkRow.db.insertRow(
      _session,
      state.toRow(
        accountId: accountId,
        clientId: client,
        changeSeq: await _nextChangeSeq(transaction),
      ),
      transaction: transaction,
    );
    await _writeAttributes(row.id!, state.link, transaction);
  }

  Future<void> _replace(
    LinkRow stored,
    LinkState state,
    UuidValue client,
    Transaction transaction,
  ) async {
    await LinkRow.db.updateRow(
      _session,
      state.toRow(
        accountId: accountId,
        clientId: client,
        changeSeq: await _nextChangeSeq(transaction),
      )..id = stored.id,
      transaction: transaction,
    );
    await _writeAttributes(stored.id!, state.link, transaction);
    if (state.deletedAt != null) {
      await _dropArticle(_session, stored.id!, transaction);
    }
  }

  /// Deletes the article of the link row [id] (GH-41 Decision 13): a
  /// link that becomes a tombstone loses its text in the same transaction.
  static Future<void> _dropArticle(
    Session session,
    int id,
    Transaction transaction,
  ) => ArticleRow.db.deleteWhere(
    session,
    where: (t) => t.linkId.equals(id),
    transaction: transaction,
  );

  /// Writes the `jsonb` column that the generated model does not have
  /// (GH-41 spec, Decision 5), in the transaction of the row write.
  Future<void> _writeAttributes(
    int id,
    Link link,
    Transaction transaction,
  ) => _session.db.unsafeExecute(
    'UPDATE link SET "customAttributes" = @attributes::jsonb WHERE id = @id',
    parameters: QueryParameters.named({
      'attributes': link.customAttributesJson,
      'id': id,
    }),
    transaction: transaction,
  );

  /// The rows of [rows] with their `customAttributes`, in the same order.
  /// The database leaves out the namespaces of [omit], so the server does
  /// not read them.
  Future<List<StoredLink>> _withAttributes(
    List<LinkRow> rows,
    Transaction? transaction, {
    List<String> omit = const [],
  }) async {
    if (rows.isEmpty) return const [];
    final result = await _session.db.unsafeQuery(
      'SELECT id, ("customAttributes" - @omit::text[])::text FROM link '
      'WHERE id = ANY(@ids::bigint[])',
      parameters: QueryParameters.named({
        'ids': [for (final row in rows) row.id!],
        'omit': omit,
      }),
      transaction: transaction,
    );
    final byId = {for (final row in result) row[0]! as int: row[1]! as String};
    return [for (final row in rows) StoredLink(row, byId[row.id]!)];
  }

  /// Throws [LinkQuotaExceededException] when this transaction added
  /// [added] live links, net, and the account is now above its limit
  /// (GH40-AC3 to AC12). The caller's transaction then rolls back.
  ///
  /// A write that adds no live link runs no count, so an edit, a delete,
  /// and a repeated batch always work. Writes run one at a time under the
  /// write lock, so the count is exact.
  Future<void> _checkQuota(int added, Transaction transaction) async {
    if (added <= 0) return;
    final result = await _session.db.unsafeQuery(
      'SELECT (SELECT count(*) FROM link WHERE "accountId" = @account::uuid '
      'AND "deletedAt" IS NULL), '
      '(SELECT "maxLinks" FROM account WHERE id = @account::uuid)',
      parameters: QueryParameters.named({'account': accountId.uuid}),
      transaction: transaction,
    );
    final live = result.first[0]! as int;
    final limit = result.first[1] as int? ?? maxLinks;
    if (live > limit) {
      throw LinkQuotaExceededException(
        limit: limit,
        liveLinks: live - added,
        added: added,
      );
    }
  }

  @override
  Future<SaveResult> save(Link link) async => (await saveAll([link])).single;

  /// Saves [links] in one transaction and returns one result for each, in
  /// order. A later link with the key of an earlier one is a duplicate.
  ///
  /// A link with the key of a tombstone comes back as new only when it was
  /// saved after the delete (M11-AC13). Otherwise the result holds the
  /// stored link, and the row stays a tombstone.
  ///
  /// Throws [LinkQuotaExceededException], and stores nothing, when the new
  /// links take the account above its limit (GH40-AC3).
  Future<List<SaveResult>> saveAll(List<Link> links) =>
      _write((transaction) async {
        final results = <SaveResult>[];
        var added = 0;
        for (final link in links) {
          final stored = await _findRow(link.normalizedUrl, transaction);
          final deletedAt = stored?.row.deletedAt;
          if (stored == null) {
            await _insert(LinkState.created(link), clientId, transaction);
            results.add(SaveResult(link: link, created: true));
            added++;
          } else if (deletedAt != null && link.savedAt.isAfter(deletedAt)) {
            await _replace(
              stored.row,
              LinkState.created(link),
              clientId,
              transaction,
            );
            results.add(SaveResult(link: link, created: true));
            added++;
          } else {
            results.add(SaveResult(link: stored.toLink(), created: false));
          }
        }
        await _checkQuota(added, transaction);
        return results;
      });

  /// Merges each of [states] into the stored link of its key, in one
  /// transaction, and returns the merged state of each, in order (M11-AC5
  /// to M11-AC7). A state for a key with no row is stored as it is. A row
  /// whose merged state does not change keeps its `changeSeq`.
  ///
  /// Throws [LinkQuotaExceededException], and changes nothing, when the
  /// states add more live links than they delete and the account is then
  /// above its limit (GH40-AC8 to AC11).
  Future<List<LinkState>> mergeAll(List<LinkState> states) => _write((
    transaction,
  ) async {
    final results = <LinkState>[];
    var added = 0;
    for (final incoming in states) {
      final stored = await _findRow(incoming.key, transaction);
      if (stored == null) {
        await _insert(incoming, clientId, transaction);
        results.add(incoming);
        if (incoming.deletedAt == null) added++;
        continue;
      }
      final current = stored.toState();
      final merged = mergeLinkStates(current, incoming);
      if (merged != current) {
        await _replace(stored.row, merged, stored.row.clientId, transaction);
        if (current.deletedAt != null && merged.deletedAt == null) added++;
        if (current.deletedAt == null && merged.deletedAt != null) added--;
      }
      results.add(merged);
    }
    await _checkQuota(added, transaction);
    return results;
  });

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) => listOf(
    _session,
    accountId: accountId,
    includeArchived: includeArchived,
    limit: limit,
  );

  /// The live links of [accountId], newest first, as [list] gives them.
  /// It needs no client, so the web app reads with it (M10-AC6).
  static Future<List<Link>> listOf(
    Session session, {
    required UuidValue accountId,
    bool includeArchived = false,
    bool onlyArchived = false,
    int offset = 0,
    int? limit,
  }) async {
    if (limit != null && limit < 0) {
      throw ArgumentError.value(limit, 'limit', 'must not be negative');
    }
    if (offset < 0) {
      throw ArgumentError.value(offset, 'offset', 'must not be negative');
    }
    // Order by the code units of the normalized url (COLLATE "C"), as
    // compareForList does, whatever the collation of the database.
    final ids = await session.db.unsafeQuery(
      'SELECT id FROM link WHERE "accountId" = @account '
      'AND "deletedAt" IS NULL '
      '${onlyArchived ? 'AND "archivedAt" IS NOT NULL ' : ''}'
      '${includeArchived || onlyArchived ? '' : 'AND "archivedAt" IS NULL '}'
      'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC '
      '${limit == null ? '' : 'LIMIT @limit '}'
      '${offset == 0 ? '' : 'OFFSET @offset'}',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'limit': ?limit,
        if (offset != 0) 'offset': offset,
      }),
    );
    return _linksOf(session, [for (final row in ids) row.first! as int]);
  }

  /// One page of the archived links of the account that are not deleted,
  /// newest archive first, with the row id as the tie-break (GH69-AC18).
  /// [after] is the archive time and id of the last link of the page
  /// before, or null for the first page. It reads at most [limit] links,
  /// and one more to know whether more follow.
  ///
  /// The order is a keyset, so a link that is deleted or archived between
  /// two pages moves no other link.
  static Future<
    ({List<Link> links, ({DateTime at, int id})? last, bool hasMore})
  >
  archivedPageOf(
    Session session, {
    required UuidValue accountId,
    ({DateTime at, int id})? after,
    required int limit,
  }) async {
    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'must be 1 or more');
    }
    final rows = await session.db.unsafeQuery(
      'SELECT id, "archivedAt" FROM link WHERE "accountId" = @account '
      'AND "deletedAt" IS NULL AND "archivedAt" IS NOT NULL '
      '${after == null ? '' : 'AND ("archivedAt", id) < (@at::timestamp, @id) '}'
      'ORDER BY "archivedAt" DESC, id DESC LIMIT @limit',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'limit': limit + 1,
        if (after != null) 'at': _timestampText(after.at),
        if (after != null) 'id': after.id,
      }),
    );
    final keys = [
      for (final row in rows.take(limit))
        (at: _utc(row[1]! as DateTime), id: row[0]! as int),
    ];
    return (
      links: await _linksOf(session, [for (final key in keys) key.id]),
      last: keys.isEmpty ? after : keys.last,
      hasMore: rows.length > limit,
    );
  }

  /// [time] as `timestamp without time zone` text, in UTC, to the
  /// microsecond, as Serverpod stores it.
  static String _timestampText(DateTime time) {
    final utc = time.toUtc().toIso8601String();
    return utc.substring(0, utc.length - 1);
  }

  /// A `timestamp without time zone` value as a UTC time.
  static DateTime _utc(DateTime time) {
    return time.isUtc
        ? time
        : DateTime.utc(
            time.year,
            time.month,
            time.day,
            time.hour,
            time.minute,
            time.second,
            time.millisecond,
            time.microsecond,
          );
  }

  /// The links with the ids of [order], in that order, each with its
  /// `customAttributes`. [onRead] gets the number of rows that it read.
  static Future<List<Link>> _linksOf(
    Session session,
    List<int> order, {
    void Function(int rows)? onRead,
  }) async {
    if (order.isEmpty) return List.unmodifiable(const <Link>[]);
    onRead?.call(order.length);
    final rows = await session.db.unsafeQuery(
      'SELECT id, "customAttributes"::text FROM link '
      'WHERE id = ANY(@ids::bigint[])',
      parameters: QueryParameters.named({'ids': order}),
    );
    final attributes = {
      for (final row in rows) row[0]! as int: row[1]! as String,
    };
    final found = await LinkRow.db.find(
      session,
      where: (t) => t.id.inSet(order.toSet()),
    );
    final byId = {for (final row in found) row.id!: row};
    return List.unmodifiable([
      for (final id in order) StoredLink(byId[id]!, attributes[id]!).toLink(),
    ]);
  }

  /// A test sets it to count the full rows that a query reads (GH77-AC4).
  void Function(int rows)? onRowsRead;

  /// The rows of one page of [search]. The search reads only the id, the
  /// title, and the two URLs of a row, so a page is small.
  static const searchPageSize = 5000;

  /// The first [limit] live links, in the order of [list], whose title or
  /// URL holds each of [words] (GH77-AC1). [words] are in lower case, and
  /// the comparison is that of Dart's `toLowerCase`, as the local MCP
  /// server makes it. No word gives no link.
  ///
  /// The search reads the titles and URLs of the account in pages of
  /// [pageSize] rows and stops at [limit] matches. It reads a full row,
  /// with `customAttributes`, only of a link that it returns. So its
  /// memory does not grow with the number of links of the account.
  Future<List<Link>> search(
    List<String> words, {
    required bool includeArchived,
    required int limit,
    int pageSize = searchPageSize,
  }) async {
    if (pageSize < 1) {
      throw ArgumentError.value(pageSize, 'pageSize', 'must be 1 or more');
    }
    if (words.isEmpty || limit < 1) return List.unmodifiable(const <Link>[]);
    final page = await _pageIds(
      words: words,
      includeArchived: includeArchived,
      limit: limit,
      pageSize: pageSize,
      lookAhead: false,
    );
    return _linksOf(_session, page.ids, onRead: onRowsRead);
  }

  /// One page of the list, or of a search when [words] is not null, as
  /// states with no `customAttributes` (GH77-AC29, AC30, AC32). The page
  /// starts after [after] and has at most [limit] links that are not
  /// archived. `next` is the place of its last link when a link follows,
  /// or null.
  ///
  /// [words] are in lower case, with the rule of [search]. No word gives
  /// no link.
  Future<({List<LinkState> states, ListPlace? next})> statePage({
    required int limit,
    List<String>? words,
    ListPlace? after,
  }) async {
    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'must be 1 or more');
    }
    if (words != null && words.isEmpty) {
      return (states: List<LinkState>.unmodifiable(const []), next: null);
    }
    final page = await _pageIds(
      words: words,
      includeArchived: false,
      limit: limit,
      after: after,
    );
    final rows = await LinkRow.db.find(
      _session,
      where: (t) => t.id.inSet(page.ids.toSet()),
    );
    final byId = {for (final row in rows) row.id!: row};
    return (
      states: List<LinkState>.unmodifiable([
        for (final id in page.ids) StoredLink(byId[id]!, '{}').toState(),
      ]),
      next: page.next,
    );
  }

  /// The ids of at most [limit] live links after [after], in the order of
  /// [list], whose title or URL holds each of [words]. Null [words] takes
  /// each link.
  ///
  /// It reads the titles and URLs in pages of [pageSize] rows, so its
  /// memory does not grow with the number of links of the account. With
  /// [lookAhead] it reads on to the next match, and `next` is the place of
  /// the last id when there is one.
  Future<({List<int> ids, ListPlace? next})> _pageIds({
    required List<String>? words,
    required bool includeArchived,
    required int limit,
    ListPlace? after,
    int pageSize = searchPageSize,
    bool lookAhead = true,
  }) async {
    final found = <int>[];
    ListPlace? last;
    var at = after;
    var more = false;
    // Postgres drops most rows that cannot match, so few rows come here.
    // The check in Dart below stays the rule.
    final patterns = [
      for (final word in words ?? const <String>[]) ?_asciiPattern(word),
    ];
    scan:
    while (found.length < limit || lookAhead) {
      final want = words == null ? limit + 1 - found.length : pageSize;
      // The page after [at] in the order of the list. The first condition
      // lets Postgres start at that time in an index.
      final rows = await _session.db.unsafeQuery(
        // The text of the time has another name than the column, so
        // ORDER BY sorts the column and can use its index.
        'SELECT id, title, url, "savedAt"::text AS saved, "normalizedUrl" '
        'FROM link '
        'WHERE "accountId" = @account AND "deletedAt" IS NULL '
        '${includeArchived ? '' : 'AND "archivedAt" IS NULL '}'
        '${at == null ? '' : 'AND "savedAt" <= @saved::timestamp '
                  'AND ("savedAt" < @saved::timestamp '
                  'OR "normalizedUrl" COLLATE "C" > @key) '}'
        '${[for (var i = 0; i < patterns.length; i++) "AND (title || chr(10) || url) ~ @word$i "].join()}'
        'ORDER BY link."savedAt" DESC, "normalizedUrl" COLLATE "C" ASC '
        'LIMIT @page',
        parameters: QueryParameters.named({
          'account': accountId.uuid,
          'page': want,
          'saved': ?at?.saved,
          'key': ?at?.key,
          for (final (i, pattern) in patterns.indexed) 'word$i': pattern,
        }),
      );
      for (final row in rows) {
        if (words != null) {
          final text = '${row[1]}\n${row[2]}'.toLowerCase();
          if (!words.every(text.contains)) continue;
        }
        if (found.length == limit) {
          more = true;
          break scan;
        }
        found.add(row[0]! as int);
        last = (saved: row[3]! as String, key: row[4]! as String);
      }
      if (rows.length < want) break;
      at = (saved: rows.last[3]! as String, key: rows.last[4]! as String);
    }
    return (ids: found, next: more ? last : null);
  }

  /// The first [limit] live links, in the order of [list], that are
  /// archived or not as [archived] says, and read or not as [read] says
  /// (GH77-AC2). A null [read] takes both. The database does the filter
  /// and the limit.
  Future<List<Link>> listWhere({
    required bool archived,
    required bool? read,
    required int limit,
  }) async {
    if (limit < 1) return List.unmodifiable(const <Link>[]);
    final ids = await _session.db.unsafeQuery(
      'SELECT id FROM link WHERE "accountId" = @account '
      'AND "deletedAt" IS NULL '
      'AND "archivedAt" IS ${archived ? 'NOT ' : ''}NULL '
      '${read == null ? '' : 'AND "readAt" IS ${read ? 'NOT ' : ''}NULL '}'
      'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT @limit',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'limit': limit,
      }),
    );
    return _linksOf(_session, [
      for (final row in ids) row.first! as int,
    ], onRead: onRowsRead);
  }

  /// One page of the live links that match [filter], in the order of
  /// [list], as states with their `customAttributes` (GH-97). The page
  /// starts after [after] and has at most [limit] links. `next` is the
  /// place of its last link when a link follows, or null.
  Future<({List<LinkState> states, ListPlace? next})> findPage({
    required FindFilter filter,
    required int limit,
    ListPlace? after,
  }) async {
    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'must be 1 or more');
    }
    final where = <String>[
      '"accountId" = @account',
      '"deletedAt" IS NULL',
      if (filter.archived case final archived?)
        '"archivedAt" IS ${archived ? 'NOT ' : ''}NULL',
      if (filter.read case final read?) '"readAt" IS ${read ? 'NOT ' : ''}NULL',
      if (after != null)
        '"savedAt" <= @saved::timestamp AND ("savedAt" < @saved::timestamp '
            'OR "normalizedUrl" COLLATE "C" > @key)',
      // Each word in the link text or in the article text (GH97-AC3). One
      // subquery for each word joins the ids from the two GIN indexes. An
      // OR of the two conditions would make Postgres read every link.
      for (var i = 0; i < filter.words.length; i++)
        'id IN (SELECT id FROM link AS found '
            'WHERE found."accountId" = @account AND '
            "${_linkSearch.replaceAll('"customAttributes"', 'found."customAttributes"')} "
            "@@ to_tsquery('simple', @word$i) "
            'UNION ALL SELECT "linkId" FROM article '
            "WHERE $_articleSearch @@ to_tsquery('simple', @word$i))",
      if (filter.tags.isNotEmpty) 'tags::jsonb @> @tags::jsonb',
      if (filter.hasHighlights case final has?)
        '${has ? '' : 'NOT '}jsonb_path_exists("customAttributes", '
            '$_highlightPath)',
      if (filter.hasArticle case final has?)
        '${has ? '' : 'NOT '}EXISTS (SELECT 1 FROM article '
            'WHERE article."linkId" = link.id)',
      if (filter.source != null) 'source = @source',
      if (filter.savedFrom != null) '"savedAt" >= @from::timestamp',
      if (filter.savedBefore != null) '"savedAt" < @before::timestamp',
      if (filter.attributes != null) '"customAttributes" @> @attributes::jsonb',
    ];
    // With an attributes filter, the order is an expression that no index
    // gives. Postgres then reads link_custom_attributes_idx and sorts the
    // matches. Else, as it does not know how few rows match, it walks
    // link_account_saved_at_idx: 165 ms for no match at 150,000 links,
    // against 3 ms (GH97-AC20).
    final order = filter.attributes == null
        ? 'link."savedAt"'
        : '(link."savedAt" + interval \'0 s\')';
    final rows = await _session.db.unsafeQuery(
      'SELECT id, "savedAt"::text AS saved, "normalizedUrl", '
      '"customAttributes"::text AS attributes FROM link '
      'WHERE ${where.join(' AND ')} '
      'ORDER BY $order DESC, "normalizedUrl" COLLATE "C" ASC '
      'LIMIT @limit',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'limit': limit + 1,
        'saved': ?after?.saved,
        'key': ?after?.key,
        for (final (i, word) in filter.words.indexed) 'word$i': '$word:*',
        if (filter.tags.isNotEmpty) 'tags': jsonEncode(filter.tags),
        'source': ?filter.source,
        if (filter.savedFrom case final from?) 'from': _timestampText(from),
        if (filter.savedBefore case final before?)
          'before': _timestampText(before),
        'attributes': ?filter.attributes,
      }),
    );
    final page = rows.take(limit).toList();
    final found = await LinkRow.db.find(
      _session,
      where: (t) => t.id.inSet({for (final row in page) row[0]! as int}),
    );
    final byId = {for (final row in found) row.id!: row};
    final last = page.isEmpty ? null : page.last;
    return (
      states: List<LinkState>.unmodifiable([
        for (final row in page)
          StoredLink(byId[row[0]! as int]!, row[3]! as String).toState(),
      ]),
      next: rows.length > limit && last != null
          ? (saved: last[1]! as String, key: last[2]! as String)
          : null,
    );
  }

  /// The live links, archived ones too, whose SHA-256 of the normalized
  /// URL starts with [prefix], in the order of [list] (GH77-AC3). That
  /// hash is the ref of the `atode` command and of the MCP tools.
  ///
  /// Throws [ArgumentError] when [prefix] is not 1 to 64 lower-case
  /// hexadecimal characters.
  Future<List<Link>> findByDigestPrefix(String prefix) async {
    if (!RegExp(r'^[0-9a-f]{1,64}$').hasMatch(prefix)) {
      throw ArgumentError.value(prefix, 'prefix', 'is not a part of a hash');
    }
    final ids = await _session.db.unsafeQuery(
      'SELECT id FROM link WHERE "accountId" = @account '
      'AND "deletedAt" IS NULL '
      "AND left(encode(sha256(convert_to(\"normalizedUrl\", 'UTF8')), "
      "'hex'), @length) = @prefix "
      'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC',
      parameters: QueryParameters.named({
        'account': accountId.uuid,
        'length': prefix.length,
        'prefix': prefix,
      }),
    );
    return _linksOf(_session, [
      for (final row in ids) row.first! as int,
    ], onRead: onRowsRead);
  }

  /// Returns up to [limit] rows of the account that changed after position
  /// [after], in change order. Tombstones come only with [includeDeleted].
  /// The `customAttributes` of each row come without the namespaces of
  /// [omit] (GH77-AC59).
  Future<List<StoredLink>> feed({
    required int after,
    required int limit,
    bool includeDeleted = false,
    List<String> omit = const [],
  }) async => _withAttributes(
    await LinkRow.db.find(
      _session,
      where: (t) {
        final changed = (t.changeSeq > after) & t.accountId.equals(accountId);
        return includeDeleted ? changed : changed & t.deletedAt.equals(null);
      },
      orderBy: (t) => t.changeSeq,
      limit: limit,
    ),
    null,
    omit: omit,
  );

  /// The highest position `link_id_seq` has given out, to any account, or
  /// 0 if none.
  ///
  /// It reads the sequence, so it stays right after deletes.
  Future<int> lastIssuedId() async {
    final result = await _session.db.unsafeQuery(
      "SELECT CASE WHEN is_called THEN last_value ELSE 0 END "
      "FROM link_id_seq",
    );
    return result.first.first! as int;
  }

  @override
  Future<Link?> find(String normalizedUrl) async {
    final stored = await _findRow(normalizedUrl, null);
    return stored == null || stored.row.deletedAt != null
        ? null
        : stored.toLink();
  }

  /// Replaces the fields of a live link and moves it to the end of the
  /// change feed. The clocks stay; clients change links with [mergeAll].
  @override
  Future<void> update(Link link) => _write((transaction) async {
    final stored = await _findRow(link.normalizedUrl, transaction);
    if (stored == null || stored.row.deletedAt != null) {
      throw LinkNotFoundException(link.normalizedUrl);
    }
    final state = stored.toState();
    await _replace(
      stored.row,
      LinkState(
        link: link,
        readChangedAt: _atLeast(state.readChangedAt, link.savedAt),
        archivedChangedAt: _atLeast(state.archivedChangedAt, link.savedAt),
        tagsChangedAt: _atLeast(state.tagsChangedAt, link.savedAt),
        favoriteChangedAt: _atLeast(state.favoriteChangedAt, link.savedAt),
        attributesChangedAt: _atLeast(state.attributesChangedAt, link.savedAt),
      ),
      stored.row.clientId,
      transaction,
    );
  });

  /// Makes a live link a tombstone, deleted now (M11-AC7).
  @override
  Future<bool> delete(String normalizedUrl) => _write((transaction) async {
    final stored = await _findRow(normalizedUrl, transaction);
    if (stored == null || stored.row.deletedAt != null) return false;
    final state = stored.toState();
    await _replace(
      stored.row,
      state.copyWith(
        deletedAt: _atLeast(DateTime.now().toUtc(), state.link.savedAt),
      ),
      stored.row.clientId,
      transaction,
    );
    return true;
  });

  /// Replaces one namespace of the `customAttributes` of live links, in one
  /// transaction (GH41-AC12). Returns one result for each write, in order.
  ///
  /// The stored value gets `source` (the namespace) and `importedAt` ([now],
  /// when the rest changed). The link's own fields and the other namespaces
  /// never change. Throws [ArgumentError], and changes nothing, when a
  /// result breaks a rule of `checkCustomAttributes`.
  Future<List<AttributesResult>> putAttributes(
    List<({String normalizedUrl, String namespace, Map<String, Object?> value})>
    writes, {
    required DateTime now,
  }) => _write((transaction) async {
    final results = <AttributesResult>[];
    final stamp = now.toUtc().toIso8601String();
    for (final write in writes) {
      final stored = await _findRow(write.normalizedUrl, transaction);
      if (stored == null || stored.row.deletedAt != null) {
        results.add(AttributesResult.notFound);
        continue;
      }
      final state = stored.toState();
      final current = state.link.customAttributes;
      final old = current[write.namespace];
      final oldWithout = old is Map<String, Object?>
          ? ({...old}..remove('importedAt'))
          : null;
      // The atode namespace merges with the stored value under the write
      // lock, so no write of another device is lost (GH-83). Other
      // namespaces are replaced.
      final written = write.namespace == atodeNamespace
          ? mergeAtodeAttributes(oldWithout ?? const {}, write.value)
          : write.value;
      final wanted = {...written, 'source': write.namespace}
        ..remove('importedAt');
      if (oldWithout != null && sameCustomAttributes(oldWithout, wanted)) {
        results.add(AttributesResult.unchanged);
        continue;
      }
      final attributes = checkCustomAttributes({
        ...current,
        write.namespace: {...wanted, 'importedAt': stamp},
      });
      await _replace(
        stored.row,
        state.copyWith(
          link: state.link.copyWith(customAttributes: attributes),
          attributesChangedAt: _atLeast(now.toUtc(), state.link.savedAt),
        ),
        stored.row.clientId,
        transaction,
      );
      results.add(AttributesResult.updated);
    }
    return results;
  });

  Future<StoredLink?> _findRow(
    String normalizedUrl,
    Transaction? transaction,
  ) async {
    final row = await LinkRow.db.findFirstRow(
      _session,
      where: (t) =>
          t.accountId.equals(accountId) & t.normalizedUrl.equals(normalizedUrl),
      transaction: transaction,
    );
    if (row == null) return null;
    return (await _withAttributes([row], transaction)).single;
  }
}

DateTime _atLeast(DateTime time, DateTime floor) =>
    time.isBefore(floor) ? floor : time;

/// A Postgres regular expression that matches each text whose lower case
/// form in Dart holds [word], or null when [word] has a character that is
/// not printable ASCII. It can match more texts, never fewer: the search
/// checks each row again in Dart.
///
/// Each letter matches in both cases. `k` and `i` also match the Kelvin
/// sign and the capital I with a dot, which Dart makes `k` and `i` plus a
/// combining dot. Each other character matches only itself.
String? _asciiPattern(String word) {
  final pattern = StringBuffer();
  for (final unit in word.codeUnits) {
    if (unit < 0x21 || unit > 0x7e) return null;
    final char = String.fromCharCode(unit);
    if (unit >= 0x61 && unit <= 0x7a) {
      final extra = switch (char) {
        'k' => '\u212A',
        'i' => '\u0130',
        _ => '',
      };
      pattern.write('[$char${char.toUpperCase()}$extra]');
    } else if (unit >= 0x41 && unit <= 0x5a) {
      // A word is in lower case, so a capital letter never matches.
      return null;
    } else if (unit >= 0x30 && unit <= 0x39) {
      pattern.write(char);
    } else {
      // A backslash makes each ASCII punctuation character a literal.
      pattern.write('\\$char');
    }
  }
  return '$pattern';
}

/// A place in the list of an account: the `savedAt` of a link as Postgres
/// writes it, and its normalized URL (GH77-AC29).
typedef ListPlace = ({String saved, String key});

/// The ASCII characters that are not letters or digits, and white space.
/// They separate words in the text of a link and in a [FindFilter] text
/// (GH-97 Decision 4). Postgres uses the same set in `atode_link_search`.
final _wordBreak = RegExp(r'[\x00-\x2F\x3A-\x40\x5B-\x60\x7B-\x7F\s]+');

/// The words of the search [text] of `link.find` (GH-97). A word has no
/// ASCII punctuation, so it is safe in a `tsquery`.
List<String> searchWords(String text) => [
  for (final word in text.split(_wordBreak))
    if (word.isNotEmpty) word,
];

/// The checked filters of `link.find` (GH-97). Null takes both values.
final class FindFilter {
  const FindFilter({
    this.words = const [],
    this.archived,
    this.read,
    this.tags = const [],
    this.hasHighlights,
    this.hasArticle,
    this.source,
    this.savedFrom,
    this.savedBefore,
    this.attributes,
  });

  /// Words of [searchWords]. Each must start a word of the link text or
  /// of the article text.
  final List<String> words;
  final bool? archived;
  final bool? read;
  final List<String> tags;
  final bool? hasHighlights;
  final bool? hasArticle;

  /// A `LinkSource` name.
  final String? source;
  final DateTime? savedFrom;
  final DateTime? savedBefore;

  /// The JSON text of an object that `customAttributes` must contain.
  final String? attributes;
}

/// The `tsvector` of the link text, as the index `link_search_idx` has it.
const _linkSearch = 'atode_link_search(title, url, tags, "customAttributes")';

/// The `tsvector` of an article text, as `article_search_idx` has it.
const _articleSearch =
    "to_tsvector('simple'::regconfig, left(markdown, 100000))";

/// A deleted highlight has no `content` (GH82-AC1).
const _highlightPath = r"'$.*.highlights[*] ? (exists(@.content))'";
