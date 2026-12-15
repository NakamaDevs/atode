@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart' show Session, UuidValue;
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

final saved = DateTime.utc(2026, 12, 7);

String key(String path) => 'https://example.com/$path';

LinkData link(String path) => Link.capture(
  url: key(path),
  title: 'Synthetic link $path',
  savedAt: saved,
  source: LinkSource.goodLinks,
).toData();

ArticleUpdate article(
  String path,
  String markdown, {
  String source = 'goodlinks',
}) =>
    ArticleUpdate(normalizedUrl: key(path), markdown: markdown, source: source);

String digest(String text) => sha256.convert(utf8.encode(text)).toString();

Future<List<Map<String, Object?>>> rows(Session session, String sql) async {
  final result = await session.db.unsafeQuery(sql);
  return [for (final row in result) row.toColumnMap()];
}

void main() {
  withServerpod('Given article text (GH-41 step 3)', (
    unauthenticated,
    endpoints,
  ) {
    late TestSessionBuilder client;
    late TestSessionBuilder other;
    late UuidValue accountId;
    late UuidValue clientId;

    Future<TestSessionBuilder> signIn(int githubId) async {
      final accounts = Accounts(unauthenticated.build());
      final account = await accounts.findOrCreate(
        githubUserId: githubId,
        githubLogin: 'tester$githubId',
      );
      final created = await accounts.createClient(
        account.id!,
        'GH-41 articles',
      );
      if (githubId == 4101) {
        accountId = account.id!;
        clientId = created.client.id!;
      }
      return unauthenticated.copyWith(
        authentication: AuthenticationOverride.authenticationInfo(
          created.client.accountId.uuid,
          {},
          authId: created.client.id!.uuid,
        ),
      );
    }

    setUp(() async {
      client = await signIn(4101);
      other = await signIn(4102);
    });

    Future<int> articleRows() async =>
        (await client.build().db.unsafeQuery('SELECT count(*) FROM article'))
                .single
                .single!
            as int;

    test('GH41-AC26: the table article has its columns, a unique linkId '
        'with ON DELETE CASCADE, and customAttributes stays', () async {
      final session = client.build();
      final columns = await rows(
        session,
        "SELECT column_name FROM information_schema.columns "
        "WHERE table_name = 'article'",
      );
      expect(
        {for (final row in columns) row['column_name']},
        containsAll([
          'id',
          'linkId',
          'markdown',
          'source',
          'sha256',
          'bytes',
          'updatedAt',
        ]),
      );
      final foreign = await rows(
        session,
        "SELECT confdeltype::text AS d FROM pg_constraint "
        "WHERE conrelid = 'article'::regclass AND contype = 'f'",
      );
      expect(foreign.single['d'], 'c');
      final unique = await rows(
        session,
        "SELECT indexdef FROM pg_indexes WHERE tablename = 'article' "
        "AND indexdef LIKE 'CREATE UNIQUE INDEX%' "
        "AND indexdef LIKE '%(\"linkId\")%'",
      );
      expect(unique, hasLength(1));
      final attributes = await rows(
        session,
        "SELECT indexname FROM pg_indexes WHERE tablename = 'link' "
        "AND indexname = 'link_custom_attributes_idx'",
      );
      expect(attributes, hasLength(1));
    });

    test('GH41-AC27: put stores an article, and read gives it with its '
        'source, SHA-256, and size', () async {
      await endpoints.link.save(client, [link('a')]);
      const text = '# Synthetic heading\n\nSynthetic text with é.\n';
      final results = await endpoints.article.put(client, [
        article('a', text),
      ], false);
      expect(results, [ArticleResult.stored]);
      final read = await endpoints.article.read(client, key('a'));
      expect(read, isNotNull);
      expect(read!.normalizedUrl, key('a'));
      expect(read.markdown, text);
      expect(read.source, 'goodlinks');
      expect(read.sha256, digest(text));
      expect(read.bytes, utf8.encode(text).length);
    });

    test(
      'GH41-AC28: the same text again is unchanged, and updatedAt stays',
      () async {
        await endpoints.link.save(client, [link('a')]);
        await endpoints.article.put(client, [article('a', 'Synthetic')], false);
        final first = await endpoints.article.read(client, key('a'));
        final again = await endpoints.article.put(client, [
          article('a', 'Synthetic'),
        ], false);
        expect(again, [ArticleResult.unchanged]);
        final second = await endpoints.article.read(client, key('a'));
        expect(second!.updatedAt, first!.updatedAt);

        final changed = await endpoints.article.put(client, [
          article('a', 'Synthetic, changed'),
        ], false);
        expect(changed, [ArticleResult.stored]);
      },
    );

    test(
      'GH41-AC29: an article write adds nothing to the change feed',
      () async {
        await endpoints.link.save(client, [link('a')]);
        var page = await endpoints.link.changes(client, null, 500);
        while (page.hasMore) {
          page = await endpoints.link.changes(client, page.cursor, 500);
        }
        final before = page.states.single;
        await endpoints.article.put(client, [article('a', 'Synthetic')], false);
        final after = await endpoints.link.changes(client, page.cursor, 500);
        expect(after.states, isEmpty);
        final all = await endpoints.link.changes(client, null, 500);
        expect(all.states.single.toJson(), before.toJson());
      },
    );

    test('GH41-AC30: a tombstone and a missing link give notFound', () async {
      await endpoints.link.save(client, [link('gone')]);
      await PostgresLinkStore(
        client.build(),
        accountId: accountId,
        clientId: clientId,
      ).delete(key('gone'));
      final results = await endpoints.article.put(client, [
        article('gone', 'Synthetic'),
        article('never', 'Synthetic'),
      ], false);
      expect(results, [ArticleResult.notFound, ArticleResult.notFound]);
      expect(await articleRows(), 0);
      expect(await endpoints.article.read(client, key('gone')), isNull);
    });

    test('GH41-AC31: each account sees only its own articles', () async {
      await endpoints.link.save(client, [link('a')]);
      await endpoints.link.save(other, [link('a')]);
      await endpoints.article.put(client, [article('a', 'Synthetic')], false);
      expect(await endpoints.article.read(other, key('a')), isNull);
      final page = await endpoints.article.digests(other, '', 1000);
      expect(page.digests, isEmpty);
      expect(await endpoints.article.readMany(other, [key('a')]), isEmpty);
    });

    group(
      'GH41-AC32: put refuses a request over a limit and stores nothing',
      () {
        const mib = 1024 * 1024;
        final cases = <String, List<ArticleUpdate> Function()>{
          '51 articles': () => [
            for (var i = 0; i < 51; i++) article('a', 'Synthetic $i'),
          ],
          'one article of 1 MiB and 1 byte': () => [
            article('a', 'x' * (mib + 1)),
          ],
          '1 MiB and 1 byte in all': () => [
            article('a', 'x' * (mib ~/ 2)),
            article('b', 'x' * (mib ~/ 2 + 1)),
          ],
          'a NUL': () => [article('a', 'Synthetic\u0000text')],
          'a source that is not a namespace name': () => [
            article('a', 'Synthetic', source: 'Good Links'),
          ],
        };
        for (final entry in cases.entries) {
          test(entry.key, () async {
            await endpoints.link.save(client, [link('a'), link('b')]);
            await expectLater(
              endpoints.article.put(
                client,
                [
                  article('b', 'Synthetic first'),
                  ...entry.value(),
                ].skip(entry.key == '51 articles' ? 1 : 0).toList(),
                false,
              ),
              throwsA(isA<InvalidArticleRequest>()),
            );
            expect(await articleRows(), 0);
          });
        }
      },
    );

    test('GH41-AC33: a delete, a sync tombstone, and the archive cleanup '
        'each remove the article', () async {
      final archived = link('archived')
          .copyWith(archivedAt: saved.add(const Duration(days: 1)));
      await endpoints.link.save(client, [
        link('deleted'),
        link('merged'),
        archived,
        link('kept'),
      ]);
      await endpoints.article.put(client, [
        for (final path in ['deleted', 'merged', 'archived', 'kept'])
          article(path, 'Synthetic $path'),
      ], false);
      expect(await articleRows(), 4);

      final session = client.build();
      await PostgresLinkStore(
        session,
        accountId: accountId,
        clientId: clientId,
      ).delete(key('deleted'));

      final states = (await endpoints.link.changes(client, null, 500)).states;
      final merged = states.singleWhere(
        (state) => state.link.normalizedUrl == key('merged'),
      );
      await endpoints.link.update(client, [
        merged.copyWith(deletedAt: DateTime.now().toUtc()),
      ]);

      await PostgresLinkStore.deleteArchivedOf(
        session,
        accountId: accountId,
        normalizedUrls: [key('archived')],
        at: DateTime.now().toUtc(),
      );

      expect(await articleRows(), 1);
      expect(
        (await endpoints.article.read(client, key('kept')))!.markdown,
        'Synthetic kept',
      );
    });

    test('GH41-AC34: digests and readMany page through the articles', () async {
      // 120 articles in pages of 50 give three pages, the last one short.
      // A small fixture keeps the test well under its timeout on a busy
      // machine.
      final paths = [for (var i = 0; i < 120; i++) 'p${'$i'.padLeft(4, '0')}'];
      for (var start = 0; start < paths.length; start += 100) {
        final chunk = paths.skip(start).take(100).toList();
        await endpoints.link.save(client, [for (final p in chunk) link(p)]);
      }
      for (var start = 0; start < paths.length; start += 50) {
        final chunk = paths.skip(start).take(50).toList();
        await endpoints.article.put(client, [
          for (final p in chunk) article(p, 'Synthetic $p'),
        ], false);
      }
      await endpoints.link.save(client, [link('tomb')]);
      await endpoints.article.put(client, [
        article('tomb', 'Synthetic'),
      ], false);
      await PostgresLinkStore(
        client.build(),
        accountId: accountId,
        clientId: clientId,
      ).delete(key('tomb'));

      final seen = <String>[];
      var after = '';
      var pages = 0;
      while (true) {
        final page = await endpoints.article.digests(client, after, 50);
        pages++;
        for (final d in page.digests) {
          seen.add(d.normalizedUrl);
          expect(
            d.sha256,
            digest('Synthetic ${d.normalizedUrl.substring(20)}'),
          );
        }
        if (!page.hasMore) break;
        after = page.digests.last.normalizedUrl;
      }
      expect(seen, [for (final p in paths) key(p)]);
      expect(pages, 3);

      final wanted = [for (var i = 49; i >= 0; i--) key(paths[i * 2])];
      final many = await endpoints.article.readMany(client, wanted);
      expect([for (final a in many) a.normalizedUrl], wanted);
      await expectLater(
        endpoints.article.readMany(client, [...wanted, key('p0001')]),
        throwsA(isA<InvalidArticleRequest>()),
      );
      await expectLater(
        endpoints.article.digests(client, '', 1001),
        throwsA(isA<InvalidArticleRequest>()),
      );
    });

    test('GH41-AC35: onlyIfMissing keeps the stored text', () async {
      await endpoints.link.save(client, [link('a'), link('b')]);
      await endpoints.article.put(client, [
        article('a', 'Synthetic first'),
      ], false);
      final results = await endpoints.article.put(client, [
        article('a', 'Synthetic other'),
        article('b', 'Synthetic new'),
      ], true);
      expect(results, [ArticleResult.kept, ArticleResult.stored]);
      expect(
        (await endpoints.article.read(client, key('a')))!.markdown,
        'Synthetic first',
      );
    });

    test('GH41-AC36: the production config takes a request of 3 MiB', () {
      final config = File('config/production.yaml').readAsStringSync();
      expect(config, contains('maxRequestSize: 3145728'));
      // The largest put: 1 MiB of quotes and line ends doubles in JSON.
      final body = jsonEncode([article('a', '"\n' * (1024 * 512)).toJson()]);
      expect(utf8.encode(body).length, lessThan(3145728));
    });
  });
}
