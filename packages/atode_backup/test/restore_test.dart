import 'dart:convert';

import 'package:atode_backup/atode_backup.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'support/fake_article_store.dart';

final saved = DateTime.utc(2026, 12, 1, 8);
final now = DateTime.utc(2026, 12, 15, 9);

/// A synthetic record as the store and the backup keep it.
Map<String, Object?> record(
  String path, {
  String host = 'example.com',
  String? title,
  List<String> tags = const [],
  bool favorite = false,
  DateTime? readAt,
  DateTime? archivedAt,
  Map<String, Object?>? attributes,
}) => {
  'url': 'https://$host/$path',
  'normalizedUrl': 'https://$host/$path',
  'title': title ?? 'Synthetic $path',
  'savedAt': saved.toIso8601String(),
  'tags': tags,
  'favorite': favorite,
  'readAt': readAt?.toIso8601String(),
  'archivedAt': archivedAt?.toIso8601String(),
  'source': 'manual',
  'customAttributes': ?attributes,
};

Link link(Map<String, Object?> json) => Link.fromJson(json);

LinkState live(Map<String, Object?> json) => LinkState.created(link(json));

LinkState tombstone(Map<String, Object?> json) =>
    LinkState.created(link(json))
        .copyWith(deletedAt: DateTime.utc(2026, 12, 9));

Map<String, Object?> namespace(String at, Map<String, Object?> fields) => {
  'importedAt': at,
  'fields': fields,
};

/// A backup folder's files with [records].
Map<String, List<int>> backupFiles(List<Map<String, Object?>> records) {
  final content = buildBackup(
    records: {for (final r in records) r['normalizedUrl']! as String: r},
    createdAt: DateTime.utc(2026, 12, 14, 21),
    device: 'desktop-macos',
    appVersion: '0.4.0',
  );
  return {for (final file in content.files) file.name: file.bytes};
}

/// A server in memory that merges by the M11 rules.
final class FakeBackend implements SyncBackend {
  FakeBackend([Iterable<LinkState> states = const []]) {
    for (final state in states) {
      this.states[state.key] = state;
    }
  }

  final states = <String, LinkState>{};
  final pushes = <int>[];

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> incoming) async {
    final list = incoming.toList();
    pushes.add(list.length);
    return [
      for (final state in list)
        states[state.key] = switch (states[state.key]) {
          null => state,
          final stored => mergeLinkStates(stored, state),
        },
    ];
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async =>
      StatePage(states: states.values, cursor: '1', hasMore: false);

  @override
  Future<void> push(Iterable<Link> links) => throw UnsupportedError('push');

  @override
  Future<SyncPage> pull(String? cursor) => throw UnsupportedError('pull');
}

/// The article refs of a backup with [texts], by key.
({Map<String, List<int>> files, List<BackupArticleRef> refs}) articleBackup(
  List<Map<String, Object?>> records,
  Map<String, String> texts,
) {
  final content = buildBackup(
    records: {for (final r in records) r['normalizedUrl']! as String: r},
    createdAt: DateTime.utc(2026, 12, 14, 21),
    device: 'desktop-macos',
    appVersion: '0.4.0',
    articles: [
      for (final MapEntry(:key, :value) in texts.entries)
        BackupArticle.text(
          normalizedUrl: key,
          source: 'goodlinks',
          text: value,
        ),
    ],
  );
  final files = content.asMap();
  return (files: files, refs: readBackupArticles(files['manifest.json']!));
}

void main() {
  group('GH-41 step 3: the restore of articles', () {
    const a = 'https://example.com/a';
    const b = 'https://example.com/b';
    const c = 'https://example.com/c';

    test('GH41-AC46: it adds missing articles and keeps newer ones', () async {
      final backup = articleBackup(
        [record('a'), record('b'), record('c')],
        {a: 'backup text of a', b: 'backup text of b', c: 'backup text of c'},
      );
      final backend = FakeBackend([
        live(record('a')),
        live(record('b')),
        tombstone(record('c')),
      ]);
      final store = FakeArticleStore(live: {a, b})..add(a, 'newer text of a');
      final plan = await readAccountAndPlan(
        backend,
        readBackupRecords(backup.files),
        now: now,
        articles: backup.refs,
        store: store,
      );
      expect(plan.toJson()['articles'], {'add': 1, 'kept': 1, 'noLink': 1});
      expect(plan.articleWrites.map((ref) => ref.normalizedUrl), [b]);

      final texts = {
        for (final ref in backup.refs)
          ref.name: utf8.decode(backup.files[ref.path]!),
      };
      final result = await applyRestore(
        backend,
        plan,
        store: store,
        readText: (ref) async => texts[ref.name]!,
      );
      expect(result.articlesStored, 1);
      expect(store.texts[b]!.markdown, 'backup text of b');
      expect(store.texts[b]!.source, 'goodlinks');
      expect(store.texts[a]!.markdown, 'newer text of a');
      expect(store.texts.containsKey(c), isFalse);
    });

    test('GH102-AC7: a backup of before a new key rule keeps its article, '
        'and adds no second link', () async {
      const key = 'https://youtu.be/1';
      final records = [
        for (final si in ['a', 'b']) record('1?si=$si', host: 'youtu.be'),
      ];
      final backup = articleBackup(records, {
        '$key?si=a': 'text a',
        '$key?si=b': 'text b',
      });
      Future<RestoreResult> restore(
        FakeBackend backend,
        FakeArticleStore store,
      ) async {
        final texts = {
          for (final ref in backup.refs)
            ref.name: utf8.decode(backup.files[ref.path]!),
        };
        return applyRestore(
          backend,
          await readAccountAndPlan(
            backend,
            readBackupRecords(backup.files),
            now: now,
            articles: backup.refs,
            store: store,
          ),
          store: store,
          readText: (ref) async => texts[ref.name]!,
        );
      }

      final empty = FakeBackend();
      final store = FakeArticleStore();
      final added = await restore(empty, store);
      expect(empty.states.keys, [key]);
      expect(added.articlesStored, 1);
      expect(store.texts[key]!.markdown, 'text a');

      final old = FakeBackend([live(records.last)]);
      final oldStore = FakeArticleStore(live: {'$key?si=b'});
      final kept = await restore(old, oldStore);
      expect(kept.written, 0);
      expect(old.states.keys, ['$key?si=b']);
      expect(oldStore.texts.keys, ['$key?si=b']);
    });

    test('a text that comes after the plan stays', () async {
      final backup = articleBackup([record('b')], {b: 'backup text of b'});
      final backend = FakeBackend([live(record('b'))]);
      final store = FakeArticleStore();
      final plan = await readAccountAndPlan(
        backend,
        readBackupRecords(backup.files),
        now: now,
        articles: backup.refs,
        store: store,
      );
      store.add(b, 'a text written after the plan');
      final result = await applyRestore(
        backend,
        plan,
        store: store,
        readText: (ref) async => 'backup text of b',
      );
      expect(result.articlesStored, 0);
      expect(result.articlesKept, 1);
      expect(store.texts[b]!.markdown, 'a text written after the plan');
    });

    test('a new link of the restore gets its article', () async {
      final backup = articleBackup([record('a')], {a: 'backup text of a'});
      final backend = FakeBackend();
      final store = FakeArticleStore();
      final plan = await readAccountAndPlan(
        backend,
        readBackupRecords(backup.files),
        now: now,
        articles: backup.refs,
        store: store,
      );
      expect(plan.count(RestoreGroup.add), 1);
      expect(plan.articles.add, 1);
      final result = await applyRestore(
        backend,
        plan,
        store: store,
        readText: (ref) async => 'backup text of a',
      );
      expect(result.written, 1);
      expect(result.articlesStored, 1);
    });

    test('batches have at most 50 articles and 1 MiB of text', () async {
      final keys = [for (var i = 0; i < 120; i++) 'https://example.com/$i'];
      final large = 'x' * (300 * 1024);
      final backup = articleBackup(
        [for (var i = 0; i < 120; i++) record('$i')],
        {for (final key in keys) key: key.endsWith('/7') ? large : 'text'},
      );
      final store = FakeArticleStore();
      final plan = await readAccountAndPlan(
        FakeBackend(),
        readBackupRecords(backup.files),
        now: now,
        articles: backup.refs,
        store: store,
      );
      final texts = {
        for (final ref in backup.refs)
          ref.name: utf8.decode(backup.files[ref.path]!),
      };
      final result = await applyRestore(
        FakeBackend(),
        plan,
        store: store,
        readText: (ref) async => texts[ref.name]!,
      );
      expect(result.articlesStored, 120);
      expect(store.puts, everyElement(lessThanOrEqualTo(50)));
      expect(store.puts.fold(0, (a, b) => a + b), 120);
    });

    test('GH41-AC47: an older backup restores with no articles', () async {
      final files = backupFiles([record('a')]);
      final manifest =
          jsonDecode(utf8.decode(files['manifest.json']!))
                as Map<String, Object?>
            ..remove('articleCount')
            ..remove('articles');
      files['manifest.json'] = utf8.encode(jsonEncode(manifest));
      expect(readBackupArticles(files['manifest.json']!), isEmpty);
      final store = FakeArticleStore();
      final plan = await readAccountAndPlan(
        FakeBackend(),
        readBackupRecords(files),
        now: now,
        articles: readBackupArticles(files['manifest.json']!),
        store: store,
      );
      expect(plan.count(RestoreGroup.add), 1);
      expect(plan.toJson()['articles'], {'add': 0, 'kept': 0, 'noLink': 0});
      final result = await applyRestore(FakeBackend(), plan, store: store);
      expect(result.written, 1);
      expect(store.puts, isEmpty);
    });

    test('a server with no article store restores the links and sends no '
        'article', () async {
      final backup = articleBackup([record('a')], {a: 'backup text of a'});
      final store = FakeArticleStore(unsupported: true);
      final backend = FakeBackend();
      final plan = await readAccountAndPlan(
        backend,
        readBackupRecords(backup.files),
        now: now,
        articles: backup.refs,
        store: store,
      );
      expect(plan.toJson()['articles'], {
        'add': 0,
        'kept': 0,
        'noLink': 0,
        'unsupported': 1,
      });
      final result = await applyRestore(
        backend,
        plan,
        store: store,
        readText: (ref) async => 'backup text of a',
      );
      expect(result.written, 1);
      expect(backend.states, hasLength(1));
    });
  });

  group('GH72-AC1: a damaged backup', () {
    test('is refused and nothing is read', () {
      final files = backupFiles([record('a')]);
      files['links.json'] = utf8.encode('[]');
      expect(
        () => readBackupRecords(files),
        throwsA(
          isA<BackupDamaged>().having(
            (e) => e.problems,
            'problems',
            isNotEmpty,
          ),
        ),
      );
    });

    test('a good backup gives its records', () {
      final records = readBackupRecords(
        backupFiles([record('a'), record('b')]),
      );
      expect(records, hasLength(2));
    });
  });

  group('GH72-AC2: each backup link goes into one group', () {
    test('add, merge, same, deleted, and not valid', () {
      final plan = planRestore(
        records: [
          record('add'),
          record(
            'merge',
            attributes: {
              'pocket': namespace('2026-12-02T00:00:00.000Z', {'id': 1}),
            },
          ),
          record('same'),
          record('deleted'),
          {'url': 'not a url'},
          'not an object',
        ],
        account: [
          live(record('merge')),
          live(record('same')),
          tombstone(record('deleted')),
          live(record('only-in-account')),
        ],
        now: now,
      );
      expect(plan.groups, {
        'https://example.com/add': RestoreGroup.add,
        'https://example.com/merge': RestoreGroup.merge,
        'https://example.com/same': RestoreGroup.same,
        'https://example.com/deleted': RestoreGroup.deleted,
      });
      expect(plan.count(RestoreGroup.add), 1);
      expect(plan.count(RestoreGroup.merge), 1);
      expect(plan.count(RestoreGroup.same), 1);
      expect(plan.count(RestoreGroup.deleted), 1);
      expect(plan.notValid, 2);
      expect(plan.writes.map((s) => s.key), [
        'https://example.com/add',
        'https://example.com/merge',
      ]);
    });
  });

  group('GH72-AC3: no link is doubled', () {
    test('two records with one normalized URL become one link', () {
      final upper = record('a', host: 'EXAMPLE.com')
        ..['normalizedUrl'] = 'https://EXAMPLE.com/a';
      final plan = planRestore(
        records: [
          record('a'),
          upper,
          record('b', host: 'example.org'),
          {
            ...record('b', host: 'example.org'),
            'url': 'https://example.org/b#part',
          },
        ],
        account: const [],
        now: now,
      );
      expect(plan.groups.keys, [
        'https://example.com/a',
        'https://example.org/b',
      ]);
      expect(plan.writes, hasLength(2));
    });

    test('a record that matches an account link is not added', () {
      final plan = planRestore(
        records: [
          {...record('a'), 'url': 'https://example.com/a#top'},
        ],
        account: [live(record('a'))],
        now: now,
      );
      expect(plan.groups, {'https://example.com/a': RestoreGroup.same});
      expect(plan.writes, isEmpty);
    });
  });

  group('GH72-AC4: the namespace rule', () {
    test('keeps the account, adds the backup, newer importedAt wins', () {
      final account = live(
        record(
          'a',
          title: 'The title of the account',
          tags: ['kept'],
          favorite: true,
          readAt: DateTime.utc(2026, 12, 3),
          attributes: {
            'goodlinks': namespace('2026-12-10T00:00:00.000Z', {'v': 'new'}),
            'notes': namespace('2026-12-05T00:00:00.000Z', {'n': 1}),
          },
        ),
      );
      final plan = planRestore(
        records: [
          record(
            'a',
            title: 'An old title',
            attributes: {
              'goodlinks': namespace('2026-12-01T00:00:00.000Z', {'v': 'old'}),
              'pocket': namespace('2026-12-02T00:00:00.000Z', {'id': 7}),
            },
          ),
        ],
        account: [account],
        now: now,
      );
      final write = plan.writes.single;
      expect(write.link.customAttributes, {
        'goodlinks': namespace('2026-12-10T00:00:00.000Z', {'v': 'new'}),
        'notes': namespace('2026-12-05T00:00:00.000Z', {'n': 1}),
        'pocket': namespace('2026-12-02T00:00:00.000Z', {'id': 7}),
      });
      expect(write.attributesChangedAt, now);
      expect(write.link.title, 'The title of the account');
      expect(write.link.tags, ['kept']);
      expect(write.link.favorite, isTrue);
      expect(write.link.readAt, DateTime.utc(2026, 12, 3));
      expect(write.readChangedAt, account.readChangedAt);
      expect(write.tagsChangedAt, account.tagsChangedAt);
    });

    test('a newer namespace of the backup wins', () {
      final plan = planRestore(
        records: [
          record(
            'a',
            attributes: {
              'goodlinks': namespace('2026-12-11T00:00:00.000Z', {'v': 'b'}),
            },
          ),
        ],
        account: [
          live(
            record(
              'a',
              attributes: {
                'goodlinks': namespace('2026-12-10T00:00:00.000Z', {'v': 'a'}),
              },
            ),
          ),
        ],
        now: now,
      );
      expect(plan.writes.single.link.customAttributes['goodlinks'], {
        'importedAt': '2026-12-11T00:00:00.000Z',
        'fields': {'v': 'b'},
      });
    });

    test('equal times or no importedAt keep the account', () {
      for (final backupValue in [
        namespace('2026-12-10T00:00:00.000Z', {'v': 'b'}),
        {
          'fields': {'v': 'b'},
        },
      ]) {
        final plan = planRestore(
          records: [
            record('a', attributes: {'goodlinks': backupValue}),
          ],
          account: [
            live(
              record(
                'a',
                attributes: {
                  'goodlinks': namespace('2026-12-10T00:00:00.000Z', {
                    'v': 'a',
                  }),
                },
              ),
            ),
          ],
          now: now,
        );
        expect(plan.groups.values.single, RestoreGroup.same);
      }
    });

    test('a merge over the limits keeps the account link', () {
      final plan = planRestore(
        records: [
          record(
            'a',
            attributes: {
              for (var i = 0; i < 20; i++) 'b$i': {'x': i},
            },
          ),
        ],
        account: [
          live(
            record(
              'a',
              attributes: {
                for (var i = 0; i < 20; i++) 'a$i': {'x': i},
              },
            ),
          ),
        ],
        now: now,
      );
      expect(plan.groups.values.single, RestoreGroup.same);
      expect(plan.tooLarge, 1);
      expect(plan.writes, isEmpty);
    });
  });

  group('GH72-AC5 to AC8: the write', () {
    test('AC6: an empty account gets every field of the backup', () async {
      final records = [
        record(
          'a',
          tags: ['one', 'two'],
          favorite: true,
          readAt: DateTime.utc(2026, 12, 3),
          archivedAt: DateTime.utc(2026, 12, 4),
          attributes: {
            'goodlinks': namespace('2026-12-02T00:00:00.000Z', {'w': 1200}),
          },
        ),
        record('b', host: 'example.org'),
      ];
      final backend = FakeBackend();
      final plan = await readAccountAndPlan(
        backend,
        readBackupRecords(backupFiles(records)),
        now: now,
      );
      expect(plan.count(RestoreGroup.add), 2);
      final result = await applyRestore(backend, plan);
      expect(result.written, 2);
      for (final r in records) {
        final stored = backend.states[r['normalizedUrl']]!;
        expect(stored.isDeleted, isFalse);
        expect(stored.link.toJson(), link(r).toJson());
      }
    });

    test('AC5: a tombstone stays a tombstone', () async {
      final backend = FakeBackend([tombstone(record('a'))]);
      final plan = await readAccountAndPlan(backend, [record('a')], now: now);
      await applyRestore(backend, plan);
      expect(plan.groups.values.single, RestoreGroup.deleted);
      expect(backend.states.values.single.isDeleted, isTrue);
      expect(backend.pushes, isEmpty);
    });

    test('AC7: a second restore changes nothing', () async {
      final records = [
        record(
          'a',
          attributes: {
            'pocket': namespace('2026-12-02T00:00:00.000Z', {'id': 1}),
          },
        ),
        record('b'),
      ];
      final backend = FakeBackend([live(record('a'))]);
      await applyRestore(
        backend,
        await readAccountAndPlan(backend, records, now: now),
      );
      final again = await readAccountAndPlan(backend, records, now: now);
      expect(again.writes, isEmpty);
      expect(again.groups.values, everyElement(RestoreGroup.same));
      final result = await applyRestore(backend, again);
      expect(result.written, 0);
      expect(backend.pushes, [2]);
    });

    test('AC8: a plan writes nothing until it is applied', () async {
      final backend = FakeBackend();
      final plan = await readAccountAndPlan(backend, [record('a')], now: now);
      expect(plan.writes, hasLength(1));
      expect(backend.pushes, isEmpty);
      expect(backend.states, isEmpty);
    });

    test('the plan as JSON has the counts and no link data', () {
      final plan = planRestore(
        records: [record('a'), 'bad'],
        account: const [],
        now: now,
      );
      final json = plan.toJson();
      expect(json, {
        'add': 1,
        'merge': 0,
        'same': 0,
        'deleted': 0,
        'notValid': 1,
        'tooLarge': 0,
        'articles': {'add': 0, 'kept': 0, 'noLink': 0},
      });
    });
  });
}
