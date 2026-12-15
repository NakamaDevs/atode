@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_server/src/mirror/mirror_postgres.dart';
import 'package:serverpod/serverpod.dart' show PostgresDatabaseConfig;
import 'package:test/test.dart';

void main() {
  test(
    'GH86-AC2: a database that is not a standby reads as a main server',
    () async {
      final read = postgresMirrorState(
        PostgresDatabaseConfig(
          host: 'localhost',
          port: 54390,
          user: 'postgres',
          password: 'atode-local-postgres',
          name: Platform.environment['SERVERPOD_DATABASE_NAME'] ?? 'atode_test',
        ),
      );
      final state = await read();
      expect(state.toJson(), {
        'role': 'main',
        'inRecovery': false,
        'receiver': null,
        'replayDelaySeconds': null,
        'unappliedBytes': null,
      });
    },
  );

  test('GH86-AC2: a database that does not answer throws', () async {
    final read = postgresMirrorState(
      PostgresDatabaseConfig(
        host: '127.0.0.1',
        port: 1,
        user: 'postgres',
        password: 'none',
        name: 'none',
      ),
    );
    await expectLater(read(), throwsA(anything));
  });
}
