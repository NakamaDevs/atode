/// Chrome with the built Atode extension, for the E2E scenarios.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:puppeteer/protocol/target.dart' show TargetInfo;
import 'package:puppeteer/puppeteer.dart';

final class ExtensionHarness {
  /// [buildDir] defaults to the release build. The GH-36 check passes the
  /// development build, `build/extension-dev`.
  ExtensionHarness(this.root, {String? buildDir})
    : buildDir = buildDir ?? p.join(root, 'apps', 'chrome_extension', 'build'),
      _first = null;

  /// A second extension, [buildDir], in the browser and the profile of
  /// [first]. It has its own ID, worker, and storage. Its [setUp] installs
  /// it, and its [tearDown] leaves the browser to [first] (GH84-AC12).
  ExtensionHarness.sameBrowser(ExtensionHarness first, this.buildDir)
    : root = first.root,
      _first = first;

  final ExtensionHarness? _first;

  /// The repository root.
  final String root;

  /// The unpacked extension that Chrome loads.
  final String buildDir;

  late final Browser browser;
  late final String extensionId;
  late final HttpServer pages;

  /// How long one worker evaluation may take.
  static const evaluateTimeout = Duration(seconds: 30);

  /// Sessions by target id. puppeteer does not export its `Session` type.
  final _sessions = <String, dynamic>{};

  static String chromePath() =>
      Platform.environment['CHROME_EXECUTABLE'] ??
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

  Map<String, Object?> get manifest =>
      jsonDecode(File(p.join(buildDir, 'manifest.json')).readAsStringSync())
          as Map<String, Object?>;

  /// Starts a page server and a fresh headless Chrome with the build.
  Future<void> setUp() async {
    if (!File(p.join(buildDir, 'manifest.json')).existsSync()) {
      throw StateError('Run mise run extension:build first ($buildDir).');
    }
    final first = _first;
    if (first != null) {
      browser = first.browser;
      pages = first.pages;
      extensionId = await browser.installExtension(buildDir);
      await _waitForWorker();
      return;
    }
    pages = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    pages.listen((request) {
      final name = request.uri.path.replaceAll('/', '');
      request.response
        ..headers.contentType = ContentType.html
        ..write('<!doctype html><title>Atode E2E $name</title><p>$name</p>');
      request.response.close();
    });
    browser = await puppeteer.launch(
      executablePath: chromePath(),
      headless: true,
      enableExtensions: true,
    );
    extensionId = await browser.installExtension(buildDir);
    await _waitForWorker();
  }

  /// Waits until the new worker answers and has registered its save hook.
  ///
  /// A worker evaluation that calls a `chrome.*` API in the first moments
  /// after install sometimes never returns, and Chrome then lists no worker.
  /// This happened with no Atode code in the evaluation, so it is a DevTools
  /// race, not an extension defect. One plain evaluation first avoids it.
  Future<void> _waitForWorker() => eventually(
    () async =>
        await inWorker<bool>(
          "() => typeof globalThis.atodeSaveTab === 'function'",
        ) ??
        false,
    reason: 'The extension worker never registered atodeSaveTab.',
  );

  Future<void> tearDown() async {
    if (_first != null) {
      for (final session in _sessions.values) {
        await (session.detach() as Future<void>);
      }
      _sessions.clear();
      return;
    }
    await browser.close();
    await pages.close(force: true);
  }

  /// A page titled `Atode E2E name`.
  String pageUrl(String name) => 'http://127.0.0.1:${pages.port}/$name';

  String extensionUrl(String path) => 'chrome-extension://$extensionId/$path';

  /// The extension's live worker targets, asked from Chrome.
  ///
  /// `browser.targets` can still list a worker that Chrome has stopped.
  Future<List<Map<String, dynamic>>> liveWorkers() async {
    final reply = await browser.connection.send('Target.getTargets', {});
    return [
      for (final info in reply['targetInfos'] as List)
        if (info['type'] == 'service_worker' &&
            (info['url'] as String).startsWith(extensionUrl('')))
          (info as Map).cast<String, dynamic>(),
    ];
  }

  /// Runs the JS [function] with [args] in the extension worker and returns
  /// its value.
  ///
  /// It uses a raw DevTools session instead of puppeteer's `Worker`, which
  /// throws "Future already completed" when the worker restarts (3.29.0).
  Future<T?> inWorker<T>(
    String function, [
    List<Object?> args = const [],
  ]) async {
    var workers = <Map<String, dynamic>>[];
    for (var i = 0; i < 100 && workers.isEmpty; i++) {
      workers = await liveWorkers();
      if (workers.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (workers.isEmpty) {
      throw StateError('The extension worker is not running.');
    }
    return _evaluate<T>(workers.first, function, args);
  }

  /// Runs the JS [function] with [args] in the DevTools [target].
  Future<T?> _evaluate<T>(
    Map<String, dynamic> target,
    String function,
    List<Object?> args,
  ) async {
    final id = target['targetId'] as String;
    final session = _sessions[id] ??= await browser.connection.createSession(
      TargetInfo.fromJson(target),
      isAutoAttachEmulated: false,
    );
    final reply =
        await (session.send('Runtime.evaluate', {
          'expression': '($function)(...${jsonEncode(args)})',
          'awaitPromise': true,
          'returnByValue': true,
        }) as Future<Map<String, dynamic>>).timeout(
          evaluateTimeout,
          onTimeout: () => throw StateError(
            'The target did not answer in $evaluateTimeout: $function',
          ),
        );
    if (reply['exceptionDetails'] != null) {
      throw StateError('The evaluation failed: ${reply['exceptionDetails']}');
    }
    return (reply['result'] as Map)['value'] as T?;
  }

  /// Stops the extension worker, as Chrome does when it is idle or after
  /// an update. The next event starts a new one (GH76-AC8).
  Future<void> stopWorker() async {
    // A DevTools session left on the worker keeps Chrome from starting it
    // again (M3-AC7). Detach first.
    for (final session in _sessions.values) {
      await (session.detach() as Future<void>);
    }
    _sessions.clear();
    final page = await browser.newPage();
    try {
      final serviceWorkers = page.devTools.serviceWorker;
      await serviceWorkers.enable();
      await serviceWorkers.stopAllWorkers();
      for (var i = 0; i < 50 && (await liveWorkers()).isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } finally {
      await page.close();
    }
    if ((await liveWorkers()).isNotEmpty) {
      throw StateError('The extension worker did not stop.');
    }
  }

  /// The key of the saves that wait for the server (GH77-AC38).
  static const outboxKey = 'atode.outbox.v1';

  /// The links of the saves that wait for the server, by normalized url.
  /// The extension keeps no other link (GH-77, Part 4).
  Future<Map<String, Object?>> waitingLinks() async {
    final states = await stored(outboxKey);
    return {
      if (states is List)
        for (final state in states)
          ((state as Map)['link'] as Map)['normalizedUrl'] as String:
              state['link'],
    };
  }

  /// The JSON value under [key] in `chrome.storage.local`, or null.
  Future<Object?> stored(String key) => inWorker<Object?>(
    'async (key) => (await chrome.storage.local.get(key))[key] ?? null',
    [key],
  );

  /// Saves [page] through the worker hook, as the toolbar button would, and
  /// returns the badge text.
  Future<String?> saveThroughWorker(Page page) async {
    await page.bringToFront();
    return inWorker<String>(
      '''async (url, title) => {
        const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
        await globalThis.atodeSaveTab({id: tab.id, url, title});
        return await chrome.action.getBadgeText({tabId: tab.id});
      }''',
      [page.url, await page.title],
    );
  }

  Future<Page> openPage(String name) async {
    final page = await browser.newPage();
    await page.goto(pageUrl(name));
    return page;
  }

  Future<Page> openPopup() async {
    final popup = await browser.newPage();
    await popup.goto(extensionUrl('index.html'));
    await popup.waitForSelector('[data-test="link-row"], [data-test="empty"]');
    return popup;
  }

  /// Saves the server [url] and [token] on the options page, and waits for
  /// "Connected.".
  Future<void> connect(String url, String token) async {
    final options = await browser.newPage();
    await options.goto(extensionUrl('options.html'));
    await options.waitForSelector('[data-test="server-url"]');
    await openTokenSection(options);
    for (final (selector, value) in [
      ('[data-test="server-url"]', url),
      ('[data-test="token"]', token),
    ]) {
      await options.click(selector, clickCount: 3);
      await options.keyboard.press(Key.backspace);
      await options.type(selector, value);
    }
    await options.click('[data-action="save"]');
    await eventually(
      () async =>
          (await options.evaluate<String?>(
            '() => document.querySelector(\'[data-test="notice"]\')'
            '?.textContent ?? null',
          ))?.contains('Connected.') ??
          false,
      reason: 'The options page did not say "Connected.".',
    );
    await options.close();
  }

  /// Opens the real toolbar popup over [page], as a click on the Atode
  /// button does, and waits for its list (GH-101). Chrome closes it when it
  /// loses the focus.
  Future<ToolbarPopup> openToolbarPopup(Page page) async {
    await page.bringToFront();
    final before = {for (final one in await _popupTargets()) one['targetId']};
    await inWorker<void>('async () => { await chrome.action.openPopup(); }');
    Map<String, dynamic>? target;
    await eventually(() async {
      target = (await _popupTargets())
          .where((one) => !before.contains(one['targetId']))
          .firstOrNull;
      return target != null;
    }, reason: 'Chrome did not open the toolbar popup.');
    final popup = ToolbarPopup._(this, target!);
    await popup.waitFor(
      '() => document.querySelector('
      '\'[data-test="link-row"], [data-test="empty"]\') !== null',
      reason: 'The toolbar popup did not show its list.',
    );
    return popup;
  }

  Future<List<Map<String, dynamic>>> _popupTargets() async {
    final reply = await browser.connection.send('Target.getTargets', {});
    return [
      for (final info in reply['targetInfos'] as List)
        if (info['type'] == 'page' && info['url'] == extensionUrl('index.html'))
          (info as Map).cast<String, dynamic>(),
    ];
  }

  /// Opens the closed token section of the [options] page (GH110-AC8).
  static Future<void> openTokenSection(Page options) async {
    const section = '[data-test="token-section"]';
    await options.waitForSelector(section);
    if (await options.$OrNull('$section[open]') == null) {
      await options.click('$section > summary');
    }
    await options.waitForSelector('[data-test="token"]', visible: true);
  }

  /// Waits until [check] returns true, or fails with [reason].
  static Future<void> eventually(
    Future<bool> Function() check, {
    required String reason,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!await check()) {
      if (DateTime.now().isAfter(deadline)) throw StateError(reason);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}

/// The popup of the toolbar button. It is not a tab, so puppeteer has no
/// `Page` for it.
final class ToolbarPopup {
  ToolbarPopup._(this._chrome, this._target);

  final ExtensionHarness _chrome;
  final Map<String, dynamic> _target;

  /// Runs the JS [function] with [args] in the popup.
  Future<T?> evaluate<T>(String function, [List<Object?> args = const []]) =>
      _chrome._evaluate<T>(_target, function, args);

  /// Waits until the JS [condition] is true, or fails with [reason].
  Future<void> waitFor(String condition, {required String reason}) =>
      ExtensionHarness.eventually(
        () async => await evaluate<bool>(condition) ?? false,
        reason: reason,
      );

  /// The text of [selector], or null when the popup does not have it.
  Future<String?> textOf(String selector) => evaluate<String>(
    '(selector) => document.querySelector(selector)?.textContent ?? null',
    [selector],
  );

  Future<void> click(String selector) => evaluate<void>(
    '(selector) => { document.querySelector(selector).click(); }',
    [selector],
  );

  /// Closes the popup, as a click outside of it does.
  Future<void> close() async {
    _chrome._sessions.remove(_target['targetId']);
    await _chrome.browser.connection.send('Target.closeTarget', {
      'targetId': _target['targetId'],
    });
  }
}
