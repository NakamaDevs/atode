import 'dart:convert';

import 'package:atode_backup/atode_backup.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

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

void main() {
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
      });
    });
  });
}
