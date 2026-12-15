@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

/// The queries of the remote MCP tools (GH77-AC1 to AC4). Each one must
/// give what a filter of the full list gives, and must not read the full
/// list to do it.
void main() {
  withServerpod('GH-77: the link queries of the MCP tools', (
    sessionBuilder,
    endpoints,
  ) {
    late PostgresLinkStore store;
    late List<Link> all;

    String digest(Link link) =>
        sha256.convert(utf8.encode(link.normalizedUrl)).toString();

    setUp(() async {
      final session = sessionBuilder.build();
      await LinkRow.db.deleteWhere(session, where: (t) => t.id.notEquals(null));
      final accounts = Accounts(session);
      Future<PostgresLinkStore> storeOf(int githubUserId) async {
        final account = await accounts.findOrCreate(
          githubUserId: githubUserId,
          githubLogin: 'queries$githubUserId',
        );
        final created = await accounts.createClient(account.id!, 'Queries');
        return PostgresLinkStore(
          session,
          accountId: account.id!,
          clientId: created.client.id!,
        );
      }

      store = await storeOf(7700001);
      final other = await storeOf(7700002);
      const words = ['Alpha', 'bravo', 'CHARLIE', 'École', 'delta'];
      final links = <Link>[];
      for (var i = 0; i < 40; i++) {
        // Groups of four links share one saved time, so a page of the
        // search ends inside a group.
        var link = Link.capture(
          url: 'https://example.com/${i.isEven ? 'Docs' : 'news'}/$i',
          title: 'Item $i ${words[i % words.length]} ${words[(i ~/ 2) % 5]}',
          savedAt: DateTime.utc(2030, 1, 1 + i ~/ 4),
          source: LinkSource.manual,
        );
        if (i % 3 == 0) link = link.markRead(DateTime.utc(2030, 3));
        if (i % 4 == 1) link = link.archive(DateTime.utc(2030, 4));
        links.add(link);
      }
      await store.saveAll(links);
      await store.delete(links[6].normalizedUrl);
      await store.delete(links[9].normalizedUrl);
      await other.save(
        Link.capture(
          url: 'https://example.com/Docs/other',
          title: 'Item 0 Alpha of another account',
          savedAt: DateTime.utc(2031),
          source: LinkSource.manual,
        ),
      );
      all = await store.list(includeArchived: true);
      expect(all, hasLength(38));
    });

    List<Link> filtered(
      String query, {
      required bool includeArchived,
      required int limit,
    }) {
      final words = [
        for (final word in query.toLowerCase().split(RegExp(r'\s+')))
          if (word.isNotEmpty) word,
      ];
      return all
          .where((link) => includeArchived || !link.isArchived)
          .where((link) {
            final text = '${link.title}\n${link.url}'.toLowerCase();
            return words.every(text.contains);
          })
          .take(limit)
          .toList();
    }

    test('GH77-AC1: search gives what a filter of the full list gives, for '
        'each page size, limit, and query', () async {
      for (final query in [
        'alpha',
        'ALPHA',
        'charlie delta',
        'docs',
        'DOCS item',
        'école',
        'ÉCOLE',
        'item 1',
        'example.com/news/3',
        'no-such-word',
        '%',
        '_',
        r'\',
        "it'em",
      ]) {
        for (final includeArchived in [false, true]) {
          for (final limit in [1, 3, 100]) {
            for (final pageSize in [1, 3, 7, 5000]) {
              final words = [
                for (final word in query.toLowerCase().split(RegExp(r'\s+')))
                  if (word.isNotEmpty) word,
              ];
              expect(
                await store.search(
                  words,
                  includeArchived: includeArchived,
                  limit: limit,
                  pageSize: pageSize,
                ),
                filtered(query, includeArchived: includeArchived, limit: limit),
                reason:
                    '"$query" archived=$includeArchived limit=$limit '
                    'pageSize=$pageSize',
              );
            }
          }
        }
      }
    });

    test('GH77-AC1: search with no word gives nothing, and a result has its '
        'customAttributes', () async {
      expect(
        await store.search(const [], includeArchived: true, limit: 10),
        isEmpty,
      );
      final key = all.first.normalizedUrl;
      await store.putAttributes([
        (
          normalizedUrl: key,
          namespace: 'goodlinks',
          value: <String, Object?>{
            'fields': {'author': 'A'},
          },
        ),
      ], now: DateTime.utc(2030, 6));
      final found = await store.search(
        [all.first.title.toLowerCase()],
        includeArchived: true,
        limit: 1,
      );
      expect(found.single.normalizedUrl, key);
      expect(found.single.customAttributes, contains('goodlinks'));
    });

    test('GH77-AC2: a filtered list gives the first links of that state, '
        'newest first', () async {
      for (final limit in [1, 5, 100]) {
        for (final (archived, read) in [
          (false, null),
          (false, false),
          (false, true),
          (true, null),
        ]) {
          expect(
            await store.listWhere(archived: archived, read: read, limit: limit),
            all
                .where((link) => link.isArchived == archived)
                .where((link) => read == null || link.isRead == read)
                .take(limit)
                .toList(),
            reason: 'archived=$archived read=$read limit=$limit',
          );
        }
      }
    });

    test('GH77-AC3: a ref finds the links whose key hash starts with it, '
        'archived links too, and no deleted link', () async {
      for (final link in all) {
        final full = digest(link);
        expect(await store.findByDigestPrefix(full), [link]);
        expect(await store.findByDigestPrefix(full.substring(0, 8)), [link]);
      }
      // One character matches many links.
      final many = await store.findByDigestPrefix('a');
      expect(
        many.map((link) => link.normalizedUrl).toSet(),
        all
            .where((link) => digest(link).startsWith('a'))
            .map((link) => link.normalizedUrl)
            .toSet(),
      );
      expect(await store.findByDigestPrefix('0' * 64), isEmpty);
      final deleted = sha256
          .convert(utf8.encode('https://example.com/Docs/6'))
          .toString();
      expect(await store.findByDigestPrefix(deleted), isEmpty);
      for (final bad in ['', 'xyz', 'A1B2', "a' OR 1=1 --", 'a%']) {
        expect(
          () => store.findByDigestPrefix(bad),
          throwsArgumentError,
          reason: bad,
        );
      }
    });

    test('GH77-AC5: the link table has an index on the account and the '
        'saved time, for the newest-first lists', () async {
      final rows = await sessionBuilder.build().db.unsafeQuery(
        'SELECT indexdef FROM pg_indexes WHERE indexname = '
        "'link_account_saved_at_idx'",
      );
      expect(rows.single.single, contains('("accountId", "savedAt")'));
    });

    test('GH77-AC4: the queries read no full row of a link that they do '
        'not return', () async {
      // The session log of the test holds each query. A query that selects
      // every column of `link` must name ids, and at most `limit` of them.
      final session = sessionBuilder.build();
      final counted = PostgresLinkStore(
        session,
        accountId: store.accountId,
        clientId: store.clientId,
      );
      final read = <int>[];
      counted.onRowsRead = read.add;
      await counted.search(['item'], includeArchived: true, limit: 3);
      await counted.listWhere(archived: false, read: null, limit: 4);
      await counted.findByDigestPrefix(digest(all.first));
      expect(read, [3, 4, 1]);
    });
  });
}
