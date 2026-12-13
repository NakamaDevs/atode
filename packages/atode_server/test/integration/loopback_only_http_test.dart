@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/stub_github.dart';

/// A non-loopback IPv4 address of this computer, or null.
Future<InternetAddress?> networkAddress() async {
  for (final interface in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  )) {
    for (final address in interface.addresses) {
      if (!address.isLoopback && !address.isLinkLocal) return address;
    }
  }
  return null;
}

void main() {
  late StubGitHub github;
  late Serverpod pod;
  late HttpClient http;
  InternetAddress? lan;

  setUpAll(() async {
    lan = await networkAddress();
    github = await StubGitHub.start();
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_GITHUB_WEB_URL': '${github.url}',
        'ATODE_GITHUB_API_URL': '${github.url}',
      },
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    // The next test file expects the database as the migrations left it.
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    await github.close();
  });

  Future<int> status(String host, int port, String path) async {
    final request = await http.getUrl(Uri.parse('http://$host:$port$path'));
    request.followRedirects = false;
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  group('GH48-AC14: a server with a stub GitHub', () {
    test('refuses a request from another address on both ports', () async {
      if (lan == null) {
        markTestSkipped('This computer has no non-loopback IPv4 address.');
        return;
      }
      final host = lan!.address;
      for (final port in [pod.server.port, pod.webServer.port!]) {
        for (final path in ['/', '/auth/github/start']) {
          expect(await status(host, port, path), 403, reason: '$port$path');
        }
      }
    });

    test('answers a request from this computer', () async {
      expect(
        await status('[::1]', pod.webServer.port!, '/auth/github/start'),
        isNot(403),
      );
      expect(await status('[::1]', pod.server.port, '/'), isNot(403));
    });
  });
}
