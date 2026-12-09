/// GH-38 end-to-end check: the extension against a real Atode server behind
/// a test proxy that answers `429` like the exe.dev proxy (GH38-AC11).
///
/// `mise run e2e` builds the extension and starts Postgres first. The proxy
/// runs in this test process, so a deployed run skips this check.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

/// A proxy in front of [server]. While [refusing] is true it answers each
/// POST with `429`, the body `Too Many Requests`, and no `Retry-After`, as
/// the exe.dev proxy does. Otherwise it forwards the request.
///
/// Its `429` allows any origin, as the M9 guard's `429` does through
/// Serverpod's header middleware. Without that header Chrome hides the
/// status from the extension, which then sees a network error. Whether the
/// exe.dev proxy's own `429` allows the origin is not measured yet (see the
/// GH-38 spec, Risks).
final class TooManyProxy {
  late final HttpServer _http;
  final _client = HttpClient()..autoUncompress = false;
  late final Uri _target;

  var refusing = false;

  /// The POSTs it answered with `429`, and the POSTs it forwarded.
  var refused = 0;
  var forwarded = 0;

  /// Every request it got, as `METHOD path status`, for a failure message.
  final seen = <String>[];

  String get url => 'http://127.0.0.1:${_http.port}/';

  Future<void> start(String target) async {
    _target = Uri.parse(target);
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen(_handle);
  }

  Future<void> _handle(HttpRequest request) async {
    final body = await request.fold<List<int>>([], (all, b) => all..addAll(b));
    seen.add(
      '${DateTime.now().toIso8601String().substring(11, 23)} '
      '${request.method} ${request.uri.path} refusing=$refusing',
    );
    if (refusing && request.method == 'POST') {
      refused++;
      request.response
        ..statusCode = HttpStatus.tooManyRequests
        ..headers.contentType = ContentType.text
        ..headers.set('access-control-allow-origin', '*')
        ..write('Too Many Requests');
      await request.response.close();
      return;
    }
    if (request.method == 'POST') forwarded++;
    final out = await _client.openUrl(
      request.method,
      _target.resolve(request.uri.toString().substring(1)),
    );
    request.headers.forEach((name, values) {
      if (name != HttpHeaders.hostHeader) out.headers.set(name, values);
    });
    out.add(body);
    final answer = await out.close();
    request.response.statusCode = answer.statusCode;
    answer.headers.forEach((name, values) {
      if (name != HttpHeaders.transferEncodingHeader) {
        request.response.headers.set(name, values);
      }
    });
    await request.response.addStream(answer);
    await request.response.close();
  }

  Future<void> stop() async {
    await _http.close(force: true);
    _client.close(force: true);
  }
}

final proxy = TooManyProxy();

Future<List<String>> liveOnServer() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return [
      for (final state in states.states)
        if (!state.isDeleted) state.link.url,
    ];
  } finally {
    client.close();
  }
}

Future<String?> textOf(Page page, String selector) => page.evaluate<String?>(
  '(s) => document.querySelector(s)?.textContent ?? null',
  args: [selector],
);

Future<void> waitForText(Page page, String selector, String text) async {
  await page.bringToFront();
  await ExtensionHarness.eventually(
    () async => (await textOf(page, selector))?.contains(text) ?? false,
    reason:
        'Expected "$text" in $selector, got '
        '"${await textOf(page, selector)}".',
  );
}

/// The extension's stored sync state.
Future<Map<String, dynamic>> syncState() async =>
    (await chrome.stored('atode.sync.v1') as Map?)?.cast<String, dynamic>() ??
    const {};

/// Connects the options page to the server through the proxy.
Future<void> connect() async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  await options.waitForSelector('[data-test="server-url"]');
  for (final (selector, value) in [
    ('[data-test="server-url"]', proxy.url),
    ('[data-test="token"]', server.token),
  ]) {
    await options.click(selector, clickCount: 3);
    await options.keyboard.press(Key.backspace);
    await options.type(selector, value);
  }
  await options.click('[data-action="save"]');
  await waitForText(options, '[data-test="notice"]', 'Connected.');
  await options.close();
}

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await proxy.start(server.url);
    await chrome.setUp();
    await connect();
  });

  tearDownAll(() async {
    if (deployedRun) return;
    final savedUnder = chrome.pageUrl('');
    try {
      await chrome.tearDown();
      await proxy.stop();
    } finally {
      await server.tearDown(savedUnder: savedUnder);
    }
  });

  test(
    'GH38-AC11: a saved link waits through the proxy 429 with "Sync waits", '
    'and reaches the server after the backoff',
    skip: deployedRun ? 'needs the local test proxy' : false,
    () async {
      proxy.refusing = true;
      final page = await chrome.openPage('gh38-backoff');
      expect(await chrome.saveThroughWorker(page), '✓');
      await page.close();
      final url = chrome.pageUrl('gh38-backoff');

      // The save waits 2 s, then its sync gets a 429 and plans a retry.
      // Only the proxy is polled here: a DevTools call into the worker every
      // 200 ms kept its 2 s timer from firing.
      await ExtensionHarness.eventually(
        () async => proxy.refused > 0,
        timeout: const Duration(seconds: 20),
        reason:
            'The sync never got a 429, or planned no retry: '
            '${proxy.refused} answers of 429, state ${await syncState()}, '
            'requests ${proxy.seen}.',
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final waiting = await syncState();
      expect(waiting['retryAt'], isNotNull);
      expect(waiting['pending'], contains(normalizeUrl(url)));
      expect(waiting['error'], isNull);

      final popup = await chrome.openPopup();
      await waitForText(
        popup,
        '[data-test="sync-status"]',
        'Sync waits: too many requests. Next try at',
      );
      expect(await popup.$OrNull('[data-url="$url"]'), isNotNull);
      await popup.close();
      expect(await liveOnServer(), isNot(contains(url)));

      // The proxy lets calls through again. The planned retry sends the link
      // with no other save or click.
      proxy.refusing = false;
      await ExtensionHarness.eventually(
        () async => (await liveOnServer()).contains(url),
        timeout: const Duration(seconds: 90),
        reason:
            'The link never reached the server after ${proxy.refused} '
            'answers of 429.',
      );
      await ExtensionHarness.eventually(
        () async => (await syncState())['retryAt'] == null,
        reason: 'The retry time stayed after a good sync.',
      );
      final after = await syncState();
      expect(after['pending'], isEmpty);
      expect(after['retries'], 0);
    },
  );
}
