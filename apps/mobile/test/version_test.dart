import 'dart:io';

import 'package:atode_client/atode_client.dart' show MemoryCredentialStore;
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_mobile/src/version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GH77-AC27 the backend sends the build of the app, with the version '
      'of pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(mobileVersion, version);
    expect(clientBuild, 'mobile/$version');
    final opened = openServerpodBackend(
      SyncSettings.parse(
        serverUrl: 'http://localhost:8190',
        token: 'a-token-that-has-thirty-two-char',
      ),
      MemoryCredentialStore(),
    );
    addTearDown(opened.close);
    expect(opened.backend.build, clientBuild);
  });
}
