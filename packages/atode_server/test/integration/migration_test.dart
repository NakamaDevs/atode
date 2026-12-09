@TestOn('vm')
library;

import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

/// The migrations of M7 (server-v0.1.0), in order.
const _m7 = ['20261207100523332', '20261207101553399'];

/// The migration of M8 (accounts and tokens).
const _m8 = '20261207180723742';

/// The migration of GH-40 (`account.maxLinks`).
const _gh40 = '20261209154305139';

/// The database of this run. `mise run dart:test` gives each run its own
/// database through SERVERPOD_DATABASE_NAME, so parallel runs in other
/// worktrees do not share data (#23).
final _runDatabase =
    Platform.environment['SERVERPOD_DATABASE_NAME'] ?? 'atode_test';

/// The scratch database of this test. It is dropped and created again.
final _database = '${_runDatabase}_migration';

Endpoint _endpoint(String database) => Endpoint(
  host: 'localhost',
  port: 54390,
  database: database,
  username: 'postgres',
  password: 'atode-local-postgres',
);

const _settings = ConnectionSettings(sslMode: SslMode.disable);

Future<void> _run(Connection connection, String migration) async {
  final sql = File('migrations/$migration/migration.sql').readAsStringSync();
  await connection.execute(sql, queryMode: QueryMode.simple);
}

List<String> _migrationsAfterM7() {
  final registry = File('migrations/migration_registry.txt')
      .readAsLinesSync()
      .where((line) => RegExp(r'^\d+$').hasMatch(line.trim()))
      .map((line) => line.trim())
      .toList();
  return registry.sublist(registry.indexOf(_m7.last) + 1);
}

void main() {
  late Connection admin;
  late Connection db;

  setUpAll(() async {
    admin = await Connection.open(_endpoint('postgres'), settings: _settings);
    await admin.execute('DROP DATABASE IF EXISTS "$_database"');
    await admin.execute('CREATE DATABASE "$_database"');
    db = await Connection.open(_endpoint(_database), settings: _settings);
  });

  tearDownAll(() async {
    await db.close();
    await admin.execute('DROP DATABASE IF EXISTS "$_database"');
    await admin.close();
  });

  test(
    'M8-AC17: the migration gives every M7 link to the migrated client',
    () async {
      for (final migration in _m7) {
        await _run(db, migration);
      }
      for (final path in ['a', 'b', 'c']) {
        await db.execute(
          Sql.named(
            'INSERT INTO link (url, "normalizedUrl", title, "savedAt", tags, '
            'favorite, source) VALUES (@url, @url, @title, now(), \'[]\', '
            'false, \'chromeExtension\')',
          ),
          parameters: {'url': 'https://example.com/$path', 'title': path},
        );
      }

      final later = _migrationsAfterM7();
      expect(later, isNotEmpty);
      for (final migration in later) {
        await _run(db, migration);
      }

      final accounts = await db.execute(
        'SELECT id::text, "githubUserId", "githubLogin" FROM account',
      );
      expect(accounts, hasLength(1));
      expect(accounts.single[0], '00000000-0000-4000-8000-000000000001');
      expect(accounts.single[1], isNull);

      final clients = await db.execute(
        'SELECT id::text, "accountId"::text, label FROM client',
      );
      expect(clients.single.toList(), [
        '00000000-0000-4000-8000-000000000002',
        '00000000-0000-4000-8000-000000000001',
        'Migrated client',
      ]);

      final links = await db.execute(
        'SELECT count(*) FROM link WHERE '
        '"accountId" = \'00000000-0000-4000-8000-000000000001\' AND '
        '"clientId" = \'00000000-0000-4000-8000-000000000002\'',
      );
      expect(links.single.single, 3);
    },
  );

  test(
    'M8-AC17: on an empty M7 database the migration makes no account',
    () async {
      await db.execute('DROP SCHEMA public CASCADE');
      await db.execute('CREATE SCHEMA public');
      for (final migration in [..._m7, ..._migrationsAfterM7()]) {
        await _run(db, migration);
      }
      expect(
        (await db.execute('SELECT count(*) FROM account')).single.single,
        0,
      );
      expect(
        (await db.execute('SELECT count(*) FROM client')).single.single,
        0,
      );
    },
  );

  test('M11-AC4: the M11 migration keeps M8 links and their cursors', () async {
    await db.execute('DROP SCHEMA public CASCADE');
    await db.execute('CREATE SCHEMA public');
    for (final migration in [..._m7, _m8]) {
      await _run(db, migration);
    }
    await db.execute(
      "INSERT INTO account (id, \"createdAt\") VALUES "
      "('00000000-0000-4000-8000-0000000000aa', now())",
    );
    await db.execute(
      "INSERT INTO client (id, \"accountId\", label, \"createdAt\") VALUES "
      "('00000000-0000-4000-8000-0000000000bb', "
      "'00000000-0000-4000-8000-0000000000aa', 'c', now())",
    );
    for (final path in ['a', 'b', 'c']) {
      await db.execute(
        Sql.named(
          'INSERT INTO link (url, "normalizedUrl", title, "savedAt", tags, '
          'favorite, source, "accountId", "clientId") VALUES (@url, @url, '
          '@url, @saved, \'[]\', false, \'chromeExtension\', '
          '\'00000000-0000-4000-8000-0000000000aa\', '
          '\'00000000-0000-4000-8000-0000000000bb\')',
        ),
        parameters: {
          'url': 'https://example.com/$path',
          'saved': DateTime.utc(2026, 12, 7, path.codeUnitAt(0) - 96),
        },
      );
    }
    final ids = [
      for (final row in await db.execute('SELECT id FROM link ORDER BY id'))
        row[0]! as int,
    ];

    final later = _migrationsAfterM7();
    for (final migration in later.sublist(later.indexOf(_m8) + 1)) {
      await _run(db, migration);
    }

    final rows = await db.execute(
      'SELECT id, "changeSeq", "savedAt", "readChangedAt", '
      '"archivedChangedAt", "tagsChangedAt", "favoriteChangedAt", '
      '"deletedAt" FROM link ORDER BY id',
    );
    expect(rows, hasLength(3));
    for (final row in rows) {
      expect(row[1], row[0], reason: 'changeSeq starts at id');
      for (final clock in row.sublist(3, 7)) {
        expect(clock, row[2], reason: 'every clock starts at savedAt');
      }
      expect(row[7], isNull);
    }
    // An M8 cursor after the first link still lists the other two.
    final after = await db.execute(
      Sql.named(
        'SELECT id FROM link WHERE "changeSeq" > @cursor ORDER BY "changeSeq"',
      ),
      parameters: {'cursor': ids.first},
    );
    expect([for (final row in after) row[0]], ids.sublist(1));
    final index = await db.execute(
      "SELECT indexdef FROM pg_indexes WHERE indexname = "
      "'link_account_change_seq_idx'",
    );
    expect(index.single.single, contains('"accountId", "changeSeq"'));
  });

  test('GH40-AC2: the GH-40 migration adds a null maxLinks to every account '
      'and keeps the other data', () async {
    await db.execute('DROP SCHEMA public CASCADE');
    await db.execute('CREATE SCHEMA public');
    final all = [..._m7, ..._migrationsAfterM7()];
    final before = all.sublist(0, all.indexOf(_gh40));
    for (final migration in before) {
      await _run(db, migration);
    }
    await db.execute(
      "INSERT INTO account (id, \"githubUserId\", \"githubLogin\", "
      "\"createdAt\") VALUES ('00000000-0000-4000-8000-0000000000aa', 7, "
      "'alice', '2026-12-07T00:00:00Z'), "
      "('00000000-0000-4000-8000-0000000000ab', 8, 'bob', "
      "'2026-12-08T00:00:00Z')",
    );
    const columns = 'id::text, "githubUserId", "githubLogin", "createdAt"';
    final old = await db.execute('SELECT $columns FROM account ORDER BY id');

    for (final migration in all.sublist(all.indexOf(_gh40))) {
      await _run(db, migration);
    }

    expect(await db.execute('SELECT $columns FROM account ORDER BY id'), old);
    final limits = await db.execute('SELECT "maxLinks" FROM account');
    expect(limits, hasLength(2));
    expect(limits.map((row) => row.single), everyElement(isNull));
  });
}
