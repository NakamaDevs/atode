import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart'
    show MemoryCredentialStore, ServerpodSyncBackend;
import 'package:test/test.dart';

void main() {
  test('GH34-AC2: the version in the code is the version in pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(atodeVersion, version);
  });

  test('GH77-AC27: the server connection sends the build of the CLI, or '
      'the build that a program gives', () {
    final credentials = MemoryCredentialStore();
    final cli = openServerpodApi('http://localhost:8190/', credentials);
    expect((cli.backend as ServerpodSyncBackend).build, 'cli/$atodeVersion');
    final other = openServerpodApi(
      'http://localhost:8190/',
      credentials,
      build: 'desktop/1.2.3',
    );
    expect((other.backend as ServerpodSyncBackend).build, 'desktop/1.2.3');
  });
}
