@TestOn('vm')
library;

import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

/// The migration of GH-51 (`oauth_client` and `client.oauthClientId`).
const _gh51 = '20261215003620486-mcp-clients';

/// The database of this run. `mise run dart:test` gives each run its own
/// database through SERVERPOD_DATABASE_NAME.
final _runDatabase =
    Platform.environment['SERVERPOD_DATABASE_NAME'] ?? 'atode_test';

/// The scratch database of this test. It is dropped and created again.
final _database = '${_runDatabase}_mcp_migration';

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

/// Every migration, in the order of the registry. A line that starts with
/// `#` is a comment.
List<String> _migrations() =>
    File('migrations/migration_registry.txt')
        .readAsLinesSync()
        .map((line) => line.trim())
        .where((line) => RegExp(r'^\d{17}').hasMatch(line))
        .toList();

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

  test('GH51-AC26: the GH-51 migration is the newest, and it keeps the '
      'tables, the customAttributes column, its index, and the rows of the '
      'migrations before it', () async {
    final all = _migrations();
    expect(all.last, _gh51);
    for (final migration in all.sublist(0, all.length - 1)) {
      await _run(db, migration);
    }
    const account = '00000000-0000-4000-8000-0000000051aa';
    const client = '00000000-0000-4000-8000-0000000051bb';
    await db.execute(
      "INSERT INTO account (id, \"githubUserId\", \"githubLogin\", "
      "\"createdAt\") VALUES ('$account', 51, 'gh51', "
      "'2026-12-14T00:00:00Z')",
    );
    await db.execute(
      "INSERT INTO client (id, \"accountId\", label, \"createdAt\") "
      "VALUES ('$client', '$account', 'Old client', '2026-12-14T00:00:00Z')",
    );
    await db.execute(
      'INSERT INTO link (url, "normalizedUrl", title, "savedAt", tags, '
      'favorite, source, "readChangedAt", "archivedChangedAt", '
      '"tagsChangedAt", "favoriteChangedAt", "changeSeq", "accountId", '
      '"clientId", "customAttributes") VALUES '
      "('https://example.com/gh51', 'https://example.com/gh51', 'GH-51', "
      "'2026-12-14T00:00:00Z', '[]', false, 'manual', "
      "'2026-12-14T00:00:00Z', '2026-12-14T00:00:00Z', "
      "'2026-12-14T00:00:00Z', '2026-12-14T00:00:00Z', 1, '$account', "
      "'$client', '{\"goodlinks\":{\"author\":\"A\"}}')",
    );
    Future<List<List<Object?>>> read(String sql) async => [
      for (final row in await db.execute(sql)) [...row],
    ];
    Future<List<List<Object?>>> columns(String table) => read(
      'SELECT column_name, data_type, is_nullable FROM '
      "information_schema.columns WHERE table_schema = 'public' AND "
      "table_name = '$table' ORDER BY ordinal_position",
    );
    final backupBefore = await columns('backup_report');
    final linkBefore = await columns('link');
    expect(backupBefore, isNotEmpty);

    await _run(db, _gh51);

    // The parts of the migrations before this one.
    expect(await columns('backup_report'), backupBefore);
    expect(await columns('link'), linkBefore);
    expect(linkBefore, contains(equals(['customAttributes', 'jsonb', 'NO'])));
    // scripts/schema-deployed.sh expects this text on production.
    expect(
      await read(
        'SELECT indexdef FROM pg_indexes WHERE indexname = '
        "'link_custom_attributes_idx'",
      ),
      [
        [
          'CREATE INDEX link_custom_attributes_idx ON public.link USING gin '
              '("customAttributes" jsonb_path_ops)',
        ],
      ],
    );
    expect(
      await read(
        'SELECT "customAttributes"::text FROM link WHERE "clientId" = '
        "'$client'",
      ),
      [
        ['{"goodlinks": {"author": "A"}}'],
      ],
    );
    // The parts of this migration. It changes no row.
    expect(await columns('oauth_client'), [
      ['id', 'uuid', 'NO'],
      ['clientId', 'text', 'NO'],
      ['source', 'text', 'NO'],
      ['name', 'text', 'NO'],
      ['redirectUris', 'json', 'NO'],
      ['fetchedAt', 'timestamp without time zone', 'YES'],
      ['addressHash', 'text', 'YES'],
      ['createdAt', 'timestamp without time zone', 'NO'],
    ]);
    expect(
      await read(
        'SELECT label, "oauthClientId" FROM client WHERE id = '
        "'$client'",
      ),
      [
        ['Old client', null],
      ],
    );
    expect(await read('SELECT count(*) FROM oauth_client'), [
      [0],
    ]);
    expect(
      await read(
        "SELECT version FROM serverpod_migrations WHERE module = 'atode'",
      ),
      [
        [_gh51],
      ],
    );
  });
}
