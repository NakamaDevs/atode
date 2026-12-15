@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_client/atode_client.dart' show MemoryCredentialStore;
import 'package:atode_local/atode_local.dart';
import 'package:test/test.dart';

void main() {
  test('GH38-AC9: each opened backend paces its calls with its own pacer', () {
    final settings = SyncSettings.parse(
      serverUrl: 'http://localhost:8190',
      token: 'a-token-that-has-thirty-two-char',
    );
    final credentials = MemoryCredentialStore();
    final first = openServerpodBackend(settings, credentials);
    final second = openServerpodBackend(settings, credentials);
    addTearDown(first.close);
    addTearDown(second.close);
    expect(first.backend.pacer, isNotNull);
    expect(first.backend.pacer!.burst, 10);
    expect(first.backend.pacer!.gap, const Duration(seconds: 1));
    expect(second.backend.pacer, isNot(same(first.backend.pacer)));
  });

  test('GH77-AC27: the backend sends the build of the extension, with the '
      'version of pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(extensionVersion, version);
    expect(clientBuild, 'chrome-extension/$version');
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
