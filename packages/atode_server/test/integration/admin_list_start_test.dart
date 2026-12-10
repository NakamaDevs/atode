@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/admin/admin_config.dart';
import 'package:test/test.dart';

void main() {
  test('GH13-AC5: a bad admin list stops the server at start', () async {
    await expectLater(
      startServer(
        ['--mode', 'test', '--apply-migrations'],
        environment: {...Platform.environment, adminIdsVariable: 'octocat'},
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains(adminIdsVariable),
        ),
      ),
    );
  });
}
