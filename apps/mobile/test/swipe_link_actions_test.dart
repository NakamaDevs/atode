import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/link_opener.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Link actions in memory: they record each call and answer with the
/// fields.
final class FakeLinkActions implements LinkActions {
  FakeLinkActions({
    List<WebBrowser>? installed,
    this.openAnswer = true,
    this.shareAnswer = true,
    this.failure,
    this.browsersFailure,
  }) : installed = installed ?? _iosBrowsers();

  List<WebBrowser> installed;
  final bool openAnswer;
  final bool shareAnswer;
  final Object? failure;
  final Object? browsersFailure;

  final openedIn = <(String, Uri)>[];
  final shared = <Uri>[];
  var browserCalls = 0;

  @override
  Future<List<WebBrowser>> browsers() async {
    browserCalls++;
    if (browsersFailure case final error?) throw error;
    return installed;
  }

  @override
  Future<bool> openIn(String browserId, Uri url) async {
    openedIn.add((browserId, url));
    if (failure case final error?) throw error;
    return openAnswer;
  }

  @override
  Future<bool> share(Uri url) async {
    shared.add(url);
    if (failure case final error?) throw error;
    return shareAnswer;
  }
}

// The platform answers in no fixed order: Dart puts Safari first.
List<WebBrowser> _iosBrowsers() => [
  WebBrowser(id: 'brave', name: 'Brave', opensHttp: true),
  WebBrowser(id: 'safari', name: 'Safari', opensHttp: false),
  WebBrowser(id: 'chrome', name: 'Chrome', opensHttp: true),
];

Link _link(String path, {String scheme = 'https'}) => Link.capture(
  url: '$scheme://example.com/$path',
  title: 'Synthetic $path',
  savedAt: DateTime.utc(2026, 12, 1),
  source: LinkSource.manual,
);

final _safari = WebBrowser(id: 'safari', name: 'Safari', opensHttp: false);
final _chrome = WebBrowser(id: 'chrome', name: 'Chrome', opensHttp: true);

List<String> _ids(Iterable<WebBrowser> browsers) => [
  for (final browser in browsers) browser.id,
];

void main() {
  group('orderBrowsers (GH-85)', () {
    test('puts Safari first on iOS, then Chrome and Brave', () {
      expect(_ids(orderBrowsers(_iosBrowsers())), [
        'safari',
        'chrome',
        'brave',
      ]);
    });

    test('puts Chrome first on Android, then Brave, then by name', () {
      final android = [
        WebBrowser(id: 'org.mozilla.firefox', name: 'Firefox', opensHttp: true),
        WebBrowser(id: 'com.brave.browser', name: 'Brave', opensHttp: true),
        WebBrowser(
          id: 'com.duckduckgo.mobile.android',
          name: 'DuckDuckGo',
          opensHttp: true,
        ),
        WebBrowser(id: 'com.android.chrome', name: 'Chrome', opensHttp: true),
      ];
      expect(_ids(orderBrowsers(android)), [
        'com.android.chrome',
        'com.brave.browser',
        'com.duckduckgo.mobile.android',
        'org.mozilla.firefox',
      ]);
    });

    test('keeps one entry for each id and drops an empty id', () {
      final list = orderBrowsers([
        WebBrowser(id: 'chrome', name: 'Chrome', opensHttp: true),
        WebBrowser(id: 'chrome', name: 'Chrome', opensHttp: true),
        WebBrowser(id: '', name: 'Nameless', opensHttp: true),
      ]);
      expect(_ids(list), ['chrome']);
    });

    test('gives an empty list when no browser is installed', () {
      expect(orderBrowsers(const []), isEmpty);
    });
  });

  group('openSavedLinkIn and shareSavedLink (GH-85)', () {
    test('open a valid link in the chosen browser', () async {
      final actions = FakeLinkActions();
      expect(
        await openSavedLinkIn('https://example.com/a', _chrome, actions),
        OpenLinkResult.opened,
      );
      expect(actions.openedIn, [
        ('chrome', Uri.parse('https://example.com/a')),
      ]);
    });

    test(
      'do not call the platform for a link that is not a web link',
      () async {
        final actions = FakeLinkActions();
        expect(
          await openSavedLinkIn('javascript:alert(1)', _safari, actions),
          OpenLinkResult.notSupported,
        );
        expect(
          await shareSavedLink('file:///etc/hosts', actions),
          OpenLinkResult.notSupported,
        );
        expect(actions.openedIn, isEmpty);
        expect(actions.shared, isEmpty);
      },
    );

    test('give an https link to Safari with no change', () async {
      final actions = FakeLinkActions();
      expect(
        await openSavedLinkIn('https://example.com/a?b=1', _safari, actions),
        OpenLinkResult.opened,
      );
      expect(actions.openedIn, [
        ('safari', Uri.parse('https://example.com/a?b=1')),
      ]);
    });

    test('do not give an http link to Safari, and do not change it to '
        'https', () async {
      final actions = FakeLinkActions();
      expect(
        await openSavedLinkIn('http://example.com/a', _safari, actions),
        OpenLinkResult.httpsOnly,
      );
      expect(actions.openedIn, isEmpty);
    });

    test('give an http link to a browser that opens http, with no '
        'change', () async {
      final actions = FakeLinkActions();
      expect(
        await openSavedLinkIn('http://example.com/a', _chrome, actions),
        OpenLinkResult.opened,
      );
      expect(actions.openedIn, [('chrome', Uri.parse('http://example.com/a'))]);
    });

    test('report a failure when the platform says no or throws', () async {
      expect(
        await openSavedLinkIn(
          'https://example.com/a',
          WebBrowser(id: 'brave', name: 'Brave', opensHttp: true),
          FakeLinkActions(openAnswer: false),
        ),
        OpenLinkResult.failed,
      );
      expect(
        await shareSavedLink(
          'https://example.com/a',
          FakeLinkActions(failure: PlatformException(code: 'channel-error')),
        ),
        OpenLinkResult.failed,
      );
    });
  });

  group('the swipe actions of a saved-link row (GH-121)', () {
    late FakeStorageArea files;
    final links = [
      _link('first'),
      _link('second'),
      _link('plain', scheme: 'http'),
    ];

    setUp(() {
      files = memoryArea();
      files.values[StorageAreaLinkStore.storageKey] = jsonEncode({
        for (final link in links) link.normalizedUrl: link.toJson(),
      });
    });

    Future<List<Uri>> start(
      WidgetTester tester,
      FakeLinkActions actions,
    ) async {
      final opened = <Uri>[];
      answerPendingShare(tester, null);
      await pumpApp(
        tester,
        AtodeMobileApp(
          controller: controllerFor(files),
          openLink: (url) async {
            opened.add(url);
            return true;
          },
          linkActions: actions,
        ),
      );
      await settleSync(tester);
      return opened;
    }

    Finder row(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byKey(const ValueKey('link-row')),
    );

    Finder swipeRow(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byKey(const ValueKey('link-swipe')),
    );

    Finder action(String id) => find.byKey(ValueKey('swipe-action-$id'));

    Future<void> swipe(WidgetTester tester, String title, double dx) async {
      // On an open row the close layer takes the touch, not the text.
      await tester.drag(find.text(title), Offset(dx, 0), warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe to the right shows Safari, Chrome, and Brave, '
        'Safari first', (tester) async {
      final actions = FakeLinkActions();
      await start(tester, actions);
      expect(action('open-in-safari'), findsNothing);
      await swipe(tester, 'Synthetic first', 300);
      final safari = tester.getRect(action('open-in-safari'));
      final chrome = tester.getRect(action('open-in-chrome'));
      final brave = tester.getRect(action('open-in-brave'));
      expect(safari.left, lessThan(chrome.left));
      expect(chrome.left, lessThan(brave.left));
      // The buttons show at the left side of their own row only.
      final box = tester.getRect(swipeRow('Synthetic first'));
      expect(safari.left, box.left);
      expect(safari.center.dy, closeTo(box.center.dy, 1));
      expect(action('share'), findsNothing);
    });

    testWidgets('a tap on a browser opens the link of that row in it', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      await swipe(tester, 'Synthetic second', 300);
      await tester.tap(action('open-in-chrome'));
      await tester.pumpAndSettle();
      expect(actions.openedIn, [
        ('chrome', Uri.parse('https://example.com/second')),
      ]);
      // The default tap did not run, and the row closed.
      expect(opened, isEmpty);
      expect(action('open-in-chrome'), findsNothing);
    });

    testWidgets('only the installed browsers show', (tester) async {
      final actions = FakeLinkActions(
        installed: [WebBrowser(id: 'safari', name: 'Safari', opensHttp: false)],
      );
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', 300);
      expect(action('open-in-safari'), findsOneWidget);
      expect(action('open-in-chrome'), findsNothing);
      expect(action('open-in-brave'), findsNothing);
    });

    testWidgets('with no browser list a swipe to the right shows nothing '
        'and the tap still opens the link', (tester) async {
      final actions = FakeLinkActions(
        browsersFailure: PlatformException(code: 'channel-error'),
      );
      final opened = await start(tester, actions);
      await swipe(tester, 'Synthetic first', 300);
      expect(find.byKey(const ValueKey('swipe-close')), findsNothing);
      await tester.tap(find.text('Synthetic first'));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://example.com/first')]);
    });

    testWidgets('the app reads the browsers again on resume', (tester) async {
      final actions = FakeLinkActions(installed: []);
      await start(tester, actions);
      expect(actions.browserCalls, 1);
      actions.installed = [
        WebBrowser(id: 'brave', name: 'Brave', opensHttp: true),
      ];
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settleSync(tester);
      expect(actions.browserCalls, 2);
      await swipe(tester, 'Synthetic first', 300);
      expect(action('open-in-brave'), findsOneWidget);
    });

    testWidgets('a browser that does not open shows a message', (tester) async {
      final actions = FakeLinkActions(openAnswer: false);
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', 300);
      await tester.tap(action('open-in-brave'));
      await tester.pump();
      expect(find.text('Could not open the link'), findsOneWidget);
      expect(
        find.text('Try again, or check that Brave is installed.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('a swipe to the left shows Share and Copy link', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', -300);
      expect(action('share'), findsOneWidget);
      expect(action('copy'), findsOneWidget);
      expect(action('open-in-safari'), findsNothing);
      final box = tester.getRect(swipeRow('Synthetic first'));
      expect(tester.getRect(action('copy')).right, box.right);
    });

    testWidgets('Share gives the URL of the row to the share sheet', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      await swipe(tester, 'Synthetic second', -300);
      await tester.tap(action('share'));
      await tester.pumpAndSettle();
      expect(actions.shared, [Uri.parse('https://example.com/second')]);
      // An http link stays http.
      await swipe(tester, 'Synthetic plain', -300);
      await tester.tap(action('share'));
      await tester.pumpAndSettle();
      expect(actions.shared.last, Uri.parse('http://example.com/plain'));
      expect(opened, isEmpty);
    });

    testWidgets('a share sheet that does not show gives a message', (
      tester,
    ) async {
      final actions = FakeLinkActions(shareAnswer: false);
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', -300);
      await tester.tap(action('share'));
      await tester.pump();
      expect(find.text('Could not share the link'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('Copy link puts the URL on the clipboard', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await start(tester, FakeLinkActions());
      await swipe(tester, 'Synthetic first', -300);
      await tester.tap(action('copy'));
      await tester.pump();
      expect(copied, 'https://example.com/first');
      expect(find.text('Link copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      // An http link stays http.
      await swipe(tester, 'Synthetic plain', -300);
      await tester.tap(action('copy'));
      await tester.pump();
      expect(copied, 'http://example.com/plain');
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('a short swipe does not keep the buttons open', (tester) async {
      await start(tester, FakeLinkActions());
      // Under half of the three buttons, and slow: the row goes back.
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Synthetic first')),
      );
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(action('open-in-safari'), findsNothing);
    });

    testWidgets('a tap on an open row closes it and does not open the link', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      await swipe(tester, 'Synthetic first', 300);
      // The close layer of the open row takes the tap.
      await tester.tap(find.text('Synthetic first'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(action('open-in-safari'), findsNothing);
      // The next tap opens it.
      await tester.tap(find.text('Synthetic first'));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://example.com/first')]);
    });

    testWidgets('a swipe on another row closes the open row', (tester) async {
      await start(tester, FakeLinkActions());
      await swipe(tester, 'Synthetic first', 300);
      await swipe(tester, 'Synthetic second', -300);
      expect(action('open-in-safari'), findsNothing);
      expect(action('share'), findsOneWidget);
    });

    testWidgets('a swipe the other way closes an open row', (tester) async {
      await start(tester, FakeLinkActions());
      await swipe(tester, 'Synthetic first', 300);
      await swipe(tester, 'Synthetic first', -300);
      expect(action('open-in-safari'), findsNothing);
      expect(action('share'), findsNothing);
    });

    testWidgets('each of eight browsers can be reached on a phone, and the '
        'row stays in reach', (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final actions = FakeLinkActions(
        installed: [
          for (var i = 1; i <= 8; i++)
            WebBrowser(
              id: 'com.example.b$i',
              name: 'Browser $i',
              opensHttp: true,
            ),
        ],
      );
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', 340);
      // A part of the row stays on the screen, so a swipe or a tap on it
      // closes the buttons.
      final close = find.byKey(const ValueKey('swipe-close'));
      expect(tester.getRect(close).left, lessThanOrEqualTo(360 - 48));
      await tester.drag(
        action('open-in-com.example.b1'),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      final last = action('open-in-com.example.b8');
      expect(
        tester.getRect(last).right,
        lessThanOrEqualTo(tester.getRect(close).left),
      );
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(actions.openedIn, [
        ('com.example.b8', Uri.parse('https://example.com/first')),
      ]);
    });

    testWidgets('a row with a session label swipes, and the label opens its '
        'session only when the row is closed', (tester) async {
      final inSession = _link('in-session').copyWith(tags: ['session:Trip']);
      files.values[StorageAreaLinkStore.storageKey] = jsonEncode({
        inSession.normalizedUrl: inSession.toJson(),
      });
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      final label = find.byKey(const ValueKey('session-label'));
      final archiveAll = find.byKey(const ValueKey('session-archive-all'));

      // A swipe can start on the label.
      await tester.drag(label, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(action('share'), findsOneWidget);
      // A tap on the label of an open row only closes the row.
      await tester.tap(label, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(action('share'), findsNothing);
      expect(archiveAll, findsNothing);

      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(archiveAll, findsOneWidget);
      expect(opened, isEmpty);
      expect(actions.openedIn, isEmpty);
    });

    testWidgets('a long press and a pull to sync open no buttons', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      await tester.longPress(find.text('Synthetic first'));
      await tester.drag(find.text('Synthetic first'), const Offset(0, 120));
      await settleSync(tester);
      expect(find.byKey(const ValueKey('swipe-close')), findsNothing);
      expect(opened, isEmpty);
      expect(actions.openedIn, isEmpty);
      expect(actions.shared, isEmpty);
    });

    testWidgets('a screen reader gets each button as an action of the row', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      final node = tester.getSemantics(row('Synthetic first'));
      final data = node.getSemanticsData();
      expect(node.flagsCollection.isLink, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      final labels = [
        for (final id in data.customSemanticsActionIds ?? <int>[])
          CustomSemanticsAction.getAction(id)!.label,
      ];
      expect(labels, ['Safari', 'Chrome', 'Brave', 'Share', 'Copy link']);
      // Run "Chrome" with no swipe.
      final chrome = data.customSemanticsActionIds!.firstWhere(
        (id) => CustomSemanticsAction.getAction(id)!.label == 'Chrome',
      );
      node.owner!.performAction(node.id, SemanticsAction.customAction, chrome);
      await tester.pumpAndSettle();
      expect(actions.openedIn, [
        ('chrome', Uri.parse('https://example.com/first')),
      ]);
      expect(opened, isEmpty);
      semantics.dispose();
    });

    testWidgets('Safari on an http link says that Safari opens only https '
        'links, and opens nothing', (tester) async {
      final actions = FakeLinkActions();
      final opened = await start(tester, actions);
      await swipe(tester, 'Synthetic plain', 300);
      await tester.tap(action('open-in-safari'));
      await tester.pump();
      expect(actions.openedIn, isEmpty);
      expect(opened, isEmpty);
      expect(find.byKey(const ValueKey('browser-https-only')), findsOneWidget);
      expect(
        find.text('Safari opens only https links from Atode'),
        findsOneWidget,
      );
      expect(
        find.text(
          'This link uses http. Tap the link to open it in your default '
          'browser.',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('Chrome on an http link gets the http URL with no change', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      await start(tester, actions);
      await swipe(tester, 'Synthetic plain', 300);
      await tester.tap(action('open-in-chrome'));
      await tester.pumpAndSettle();
      expect(actions.openedIn, [
        ('chrome', Uri.parse('http://example.com/plain')),
      ]);
    });

    testWidgets('Safari on an https link gets the https URL with no change', (
      tester,
    ) async {
      final actions = FakeLinkActions();
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', 300);
      await tester.tap(action('open-in-safari'));
      await tester.pumpAndSettle();
      expect(actions.openedIn, [
        ('safari', Uri.parse('https://example.com/first')),
      ]);
      expect(find.byKey(const ValueKey('browser-https-only')), findsNothing);
    });

    testWidgets('a button that shows is a button for a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final actions = FakeLinkActions();
      await start(tester, actions);
      await swipe(tester, 'Synthetic first', 300);
      final safari = find.semantics.byLabel('Safari');
      expect(safari, findsOne);
      tester.semantics.tap(safari);
      await tester.pumpAndSettle();
      expect(actions.openedIn, [
        ('safari', Uri.parse('https://example.com/first')),
      ]);
      semantics.dispose();
    });
  });
}
