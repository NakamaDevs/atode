@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_local/atode_local.dart';
import 'package:test/test.dart';

void main() {
  test('GH77-AC27: the backend sends the build of the extension, with the '
      'version of pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(extensionVersion, version);
    expect(clientBuild, 'chrome-extension/$version');
    final opened = openRemoteLinks(
      SyncSettings.parse(
        serverUrl: 'http://localhost:8190',
        token: 'a-token-that-has-thirty-two-char',
      ),
      MemoryCredentialStore(),
    );
    addTearDown(opened.close);
    expect(opened.links, isA<ServerpodRemoteLinks>());
  });

  test('GH77-AC27, AC35, AC36: each read of the server carries the build, '
      'and a typed refusal comes with its message', () async {
    final client = Client('http://localhost:8190/');
    addTearDown(client.close);
    final link = _RecordingLink(client);
    final links = ServerpodRemoteLinks(link);

    final page = await links.recent(limit: 50, cursor: 'c1');
    expect(page.states, isEmpty);
    expect(page.cursor, 'next');
    await links.search('dart', limit: 50);
    expect(link.calls, [
      'recent 50 c1 $clientBuild',
      'search dart 50 null $clientBuild',
    ]);

    link.refuse = true;
    await expectLater(
      links.recent(limit: 50),
      throwsA(
        isA<RemoteRefusal>().having(
          (refusal) => refusal.message,
          'message',
          'Update Atode.',
        ),
      ),
    );
  });
}

final class _RecordingLink extends EndpointLink {
  _RecordingLink(super.caller);

  final calls = <String>[];
  var refuse = false;

  @override
  Future<LinkStatePage> recent(
    int limit, {
    String? cursor,
    String? build,
  }) async {
    calls.add('recent $limit $cursor $build');
    if (refuse) {
      throw ClientUpdateRequired(
        message: 'Update Atode.',
        minimumVersion: '0.13.0',
      );
    }
    return LinkStatePage(states: <LinkStateData>[], cursor: 'next');
  }

  @override
  Future<LinkStatePage> search(
    String query,
    int limit, {
    String? cursor,
    String? build,
  }) async {
    calls.add('search $query $limit $cursor $build');
    return LinkStatePage(states: <LinkStateData>[], cursor: null);
  }
}
