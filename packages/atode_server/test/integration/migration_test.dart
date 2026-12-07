@TestOn('vm')
library;

import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

/// The migrations of M7 (server-v0.1.0), in order.
const _m7 = ['20261207100523332', '20261207101553399'];

const _database = 'atode_migration_test';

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
    admin = await Connection.open(_endpoint('atode_test'), settings: _settings);
    await admin.execute('DROP DATABASE IF EXISTS $_database');
    await admin.execute('CREATE DATABASE $_database');
    db = await Connection.open(_endpoint(_database), settings: _settings);
  });

  tearDownAll(() async {
    await db.close();
    await admin.execute('DROP DATABASE IF EXISTS $_database');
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
}
