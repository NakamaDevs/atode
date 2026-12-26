/// GH-136: the three destinations of the mobile app.
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/link_opener.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/share_inbox.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const phone = Size(390, 844);
const landscape = Size(844, 390);

LinkState saved(
  String path, {
  int minutes = 0,
  List<String> tags = const [],
  bool archived = false,
  bool read = false,
  String host = 'example.com',
}) {
  var link = Link.capture(
    url: 'https://$host/$path',
    title: 'Title $path',
    savedAt: DateTime.utc(2026, 12, 1, 12).add(Duration(minutes: minutes)),
    source: LinkSource.chromeExtension,
  ).copyWith(tags: tags);
  if (read) link = link.markRead(DateTime.utc(2026, 12, 2));
  if (archived) link = link.archive(DateTime.utc(2026, 12, 2));
  return LinkState.created(link);
}

final class _Inbox implements ShareInboxReader {
  final items = <SharedItem>[];

  @override
  Future<void> drain(Future<bool> Function(SharedItem item) receive) async {
    final now = [...items];
    items.clear();
    for (final item in now) {
      await receive(item);
    }
  }
}

final class _Actions implements LinkActions {
  @override
  Future<List<WebBrowser>> browsers() async => [
    WebBrowser(id: 'safari', name: 'Safari', opensHttp: false),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder key(String name) => find.byKey(ValueKey(name));

String? heading(WidgetTester tester) =>
    tester.widget<Text>(key('heading')).data;

ScrollPosition position(WidgetTester tester, [String list = 'links']) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(ValueKey(list), skipOffstage: false),
        matching: find.byType(Scrollable, skipOffstage: false),
        skipOffstage: false,
      ),
    )
    .position;

void main() {
  late FakeServer server;
  late MobileController controller;
  late _Inbox inbox;

  setUp(() {
    server = FakeServer();
    inbox = _Inbox();
  });

  /// Shows the app after its first sync with [links].
  Future<void> show(
    WidgetTester tester,
    List<LinkState> links, {
    Size size = phone,
  }) async {
    await resize(tester, size);
    links.forEach(server.put);
    final secrets = memoryArea();
    secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
      'serverUrl': 'http://localhost:8080/',
      'token': 'synthetic-token-0123456789-abcdefghijklmnop',
    });
    answerPendingShare(tester, null);
    controller = controllerFor(memoryArea(), secrets: secrets, server: server);
    await pumpApp(
      tester,
      AtodeMobileApp(
        controller: controller,
        inbox: inbox,
        openLink: (_) async => true,
        linkActions: _Actions(),
      ),
    );
    await settleSync(tester);
  }

  void ios() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  Future<void> resume(WidgetTester tester) async {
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
  }

  /// Scrolls the list and waits until its place is stable.
  Future<void> scrollTo(WidgetTester tester, double pixels) async {
    position(tester).jumpTo(pixels);
    await tester.pumpAndSettle();
    await tester.pump(AnchoredList.settleTime);
    await tester.pumpAndSettle();
  }

  final many = [
    for (var i = 0; i < 60; i++)
      saved('$i', minutes: i, tags: ['all', if (i.isEven) 'session:Work']),
  ];

  testWidgets('GH133-AC13 a link shared with no network shows in Saved links, '
      'Back closes the menu first, and a later sync keeps the group and the '
      'link', (tester) async {
    await show(tester, [
      saved('a', tags: ['session:Trip', 'x']),
    ]);
    await goTo(tester, 'sessions');
    await tapKey(tester, 'open-menu');
    expect(key('drawer'), findsOneWidget);

    server.failure = const SocketException('offline');
    inbox.items.add(
      SharedItem(url: 'https://example.org/shared', subject: 'Shared offline'),
    );
    await resume(tester);

    // The share changes neither the menu nor the destination.
    expect(key('drawer'), findsOneWidget);
    await systemBack(tester);
    expect(key('drawer'), findsNothing);
    expect(heading(tester), 'Sessions');
    expect(find.text('Saved'), findsOneWidget);
    await systemBack(tester);
    expect(heading(tester), 'Saved links');
    expect(find.text('Shared offline'), findsOneWidget);
    expect(find.text('Title a'), findsOneWidget);
    expect(server.states.keys, isNot(contains('https://example.org/shared')));

    server.failure = null;
    final sync = controller.sync();
    await settleSync(tester);
    await sync;
    await tester.pumpAndSettle();
    expect(server.states.keys, contains('https://example.org/shared'));
    expect(server.states['https://example.com/a']!.link.tags, [
      'session:Trip',
      'x',
    ]);
    expect(find.text('Shared offline'), findsOneWidget);
    await goTo(tester, 'sessions');
    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Trip');
    expect(find.text('Title a'), findsOneWidget);
  });

  testWidgets('GH136-AC1 the menu shows each destination and marks only the '
      'selected one', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, many);
    expect(key('navigation-drawer'), findsOneWidget);
    expect(key('navigation-tabs'), findsNothing);
    for (final (name, label, content) in [
      ('sessions', 'Sessions', 'session-row'),
      ('settings', 'Settings', 'connection'),
      ('links', 'Saved links', 'links'),
    ]) {
      await goTo(tester, name);
      expect(key('drawer'), findsNothing);
      expect(heading(tester), label);
      expect(key(content), findsOneWidget);
      await tapKey(tester, 'open-menu');
      for (final other in ['links', 'sessions', 'settings']) {
        expect(
          tester.getSemantics(key('open-$other')),
          isSemantics(
            isButton: true,
            hasTapAction: true,
            hasSelectedState: true,
            isSelected: other == name,
          ),
          reason: '$other in $name',
        );
      }
      await tapKey(tester, 'close-menu');
      expect(key('drawer'), findsNothing);
      expect(heading(tester), label);
    }
    semantics.dispose();
  });

  testWidgets('GH136-AC1 a tap on an icon button leaves no tooltip over the '
      'page, and a long press shows it', (tester) async {
    await show(tester, many);
    await goTo(tester, 'sessions');
    expect(find.text('Open menu'), findsNothing);
    final press = await tester.startGesture(tester.getCenter(key('open-menu')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Open menu'), findsOneWidget);
    await press.up();
    await tester.pumpAndSettle();
    expect(find.text('Open menu'), findsNothing);
  });

  testWidgets('GH136-AC1 the heading of Saved links is one line on a phone', (
    tester,
  ) async {
    await show(tester, many, size: const Size(360, 640));
    expect(tester.getSize(key('heading')).height, lessThan(40));
  });

  testWidgets('GH136-AC1 a tap beside the menu closes it', (tester) async {
    await show(tester, many);
    await tapKey(tester, 'open-menu');
    await tester.tapAt(const Offset(380, 500));
    await tester.pumpAndSettle();
    expect(key('drawer'), findsNothing);
    expect(heading(tester), 'Saved links');
  });

  testWidgets('GH136-AC3 on Android, Back closes the menu, then shows Saved '
      'links, then leaves the app', (tester) async {
    var left = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') left++;
        return null;
      },
    );
    await show(tester, many);
    for (final (name, label) in [
      ('sessions', 'Sessions'),
      ('settings', 'Settings'),
    ]) {
      await goTo(tester, name);
      await tapKey(tester, 'open-menu');
      await systemBack(tester);
      expect(key('drawer'), findsNothing);
      expect(heading(tester), label);
      await systemBack(tester);
      expect(heading(tester), 'Saved links');
    }
    expect(left, 0);
    await systemBack(tester);
    expect(left, 1);
  });

  testWidgets('GH136-AC3 on iOS, a swipe from the left edge closes the menu, '
      'then shows Saved links', (tester) async {
    ios();
    await show(tester, many);
    Future<void> edgeSwipe() async {
      await tester.dragFrom(const Offset(5, 500), const Offset(200, 0));
      await tester.pumpAndSettle();
    }

    await goTo(tester, 'settings');
    await tapKey(tester, 'open-menu');
    await edgeSwipe();
    expect(key('drawer'), findsNothing);
    expect(heading(tester), 'Settings');
    await edgeSwipe();
    expect(heading(tester), 'Saved links');
    // Saved links has no Back, so the row takes the swipe.
    await edgeSwipe();
    expect(heading(tester), 'Saved links');
    expect(key('swipe-action-open-in-safari'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('GH136-AC4 Back from a session returns to the place that opened '
      'it', (tester) async {
    await show(tester, many);
    await scrollTo(tester, 1000);
    final place = position(tester).pixels;
    await tester.tap(key('session-label').at(2));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Work');
    // The navigation stays in view, and Sessions is the destination.
    expect(key('open-menu'), findsOneWidget);
    await systemBack(tester);
    expect(heading(tester), 'Saved links');
    expect(position(tester).pixels, place);

    await goTo(tester, 'sessions');
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'session-back');
    expect(heading(tester), 'Sessions');
    // The destination always starts at the list.
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    await goTo(tester, 'sessions');
    expect(heading(tester), 'Sessions');
  });

  testWidgets('GH136-AC4 the archive is inside Saved links, and Back returns '
      'to the list', (tester) async {
    await show(tester, [saved('a'), saved('b', archived: true)]);
    for (final back in [
      () => systemBack(tester),
      () => tapKey(tester, 'archive-back'),
      () => goTo(tester, 'links'),
    ]) {
      await tapKey(tester, 'open-archive');
      expect(heading(tester), 'Archived');
      expect(find.text('Title b'), findsOneWidget);
      expect(key('open-menu'), findsOneWidget);
      await back();
      expect(heading(tester), 'Saved links');
      expect(find.text('Title a'), findsOneWidget);
      expect(find.text('Title b'), findsNothing);
    }
  });

  testWidgets('GH136-AC5 the filter and the place stay after a visit to the '
      'other destinations', (tester) async {
    await show(tester, many);
    await tapKey(tester, 'open-filter');
    await tester.enterText(key('filter-tags'), 'all');
    await tapKey(tester, 'apply-filter');
    await scrollTo(tester, 1200);
    final place = position(tester).pixels;
    expect(place, 1200);
    await goTo(tester, 'sessions');
    expect(key('links'), findsNothing);
    await goTo(tester, 'settings');
    await goTo(tester, 'links');
    expect(find.text('Tag: all'), findsOneWidget);
    expect(position(tester).pixels, place);
  });

  testWidgets('GH136-AC1 the count is the number of links in the list', (
    tester,
  ) async {
    await show(tester, many);
    expect(tester.widget<Text>(key('count')).data, '60');
    await tapKey(tester, 'open-filter');
    await tester.enterText(key('filter-tags'), 'session:Work');
    await tapKey(tester, 'apply-filter');
    expect(tester.widget<Text>(key('count')).data, '30');
  });

  testWidgets('GH136-AC6 a rotation keeps the session, the destination, and '
      'the place', (tester) async {
    await show(tester, many);
    await scrollTo(tester, 1000);
    final place = position(tester).pixels;
    await resize(tester, landscape);
    expect(tester.takeException(), isNull);
    expect(key('navigation-tabs'), findsOneWidget);
    expect(key('navigation-drawer'), findsNothing);
    expect(position(tester).pixels, place);
    await resize(tester, phone);
    expect(position(tester).pixels, place);

    await tester.tap(key('session-label').at(1));
    await tester.pumpAndSettle();
    position(tester, 'session-links').jumpTo(500);
    await tester.pumpAndSettle();
    for (final size in [landscape, phone]) {
      await resize(tester, size);
      expect(tester.takeException(), isNull);
      expect(heading(tester), 'Work');
      expect(position(tester, 'session-links').pixels, 500);
    }
    await systemBack(tester);
    expect(heading(tester), 'Saved links');
  });

  testWidgets('GH136-AC6 a wider screen closes the menu', (tester) async {
    await show(tester, many);
    await goTo(tester, 'sessions');
    await tapKey(tester, 'open-menu');
    // A small phone in landscape is still narrow.
    await resize(tester, const Size(667, 375));
    expect(tester.takeException(), isNull);
    expect(key('drawer'), findsOneWidget);
    await resize(tester, landscape);
    expect(key('drawer'), findsNothing);
    expect(key('navigation-tabs'), findsOneWidget);
    expect(heading(tester), 'Sessions');
  });

  testWidgets('GH136-AC6 the app keeps clear of the notch in landscape', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(
      left: 59,
      right: 59,
      bottom: 21,
    );
    tester.view.viewPadding = tester.view.padding;
    await show(tester, many, size: const Size(700, 390));
    expect(tester.getRect(key('open-menu')).left, greaterThanOrEqualTo(59));
    expect(tester.getRect(key('links')).left, 59);
    expect(tester.getRect(key('links')).right, 700 - 59);
    await tapKey(tester, 'open-menu');
    expect(tester.getRect(key('open-links')).left, greaterThanOrEqualTo(59));
  });

  for (final scale in [2.0, 3.0]) {
    for (final size in [const Size(360, 640), phone, landscape]) {
      testWidgets('GH136-AC7 text of ${(scale * 100).round()}% fits on '
          '${size.width.round()} × ${size.height.round()}', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await show(tester, [...many, saved('z', archived: true)], size: size);
        void fits(String where) =>
            expect(tester.takeException(), isNull, reason: where);
        fits('links');
        // Each large text gives the menu.
        await tapKey(tester, 'open-menu');
        fits('menu');
        for (final label in ['Saved links', 'Sessions', 'Settings']) {
          final text = tester.renderObject<RenderBox>(
            find.descendant(
              of: find.descendant(
                of: key('destinations'),
                matching: find.text(label),
              ),
              matching: find.byType(RichText),
            ),
          );
          expect((text as dynamic).didExceedMaxLines, isFalse, reason: label);
        }
        await tapKey(tester, 'close-menu');
        await tapKey(tester, 'open-archive');
        fits('archive');
        await goTo(tester, 'settings');
        fits('settings');
        await goTo(tester, 'sessions');
        fits('sessions');
        await tester.tap(find.text('Work'));
        await tester.pumpAndSettle();
        fits('session');
        // A part of the list stays in view.
        expect(tester.getSize(key('session-links')).height, greaterThan(40));
      });
    }
  }

  testWidgets('GH136-AC7 the sign-in buttons of iOS fit with text of 300%', (
    tester,
  ) async {
    ios();
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await show(tester, many, size: const Size(360, 640));
    await goTo(tester, 'settings');
    expect(tester.takeException(), isNull);
    expect(key('passkey-sign-in'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('GH136-AC6 the result of Save in Settings scrolls into view in '
      'landscape', (tester) async {
    await show(tester, many, size: landscape);
    await goTo(tester, 'settings');
    await tester.enterText(key('server-url'), 'ftp://x');
    await tester.ensureVisible(key('save-sync'));
    await tapKey(tester, 'save-sync');
    expect(
      tester.getRect(key('sync-message')).bottom,
      lessThanOrEqualTo(tester.getRect(key('status')).top),
    );
  });

  testWidgets('GH136-AC8 a screen reader gets names, the state, and no '
      'content behind the menu', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, [
      saved('a', tags: ['session:Trip']),
      saved('b', minutes: 1, read: true),
    ]);
    expect(
      tester.getSemantics(key('open-menu')),
      isSemantics(label: 'Open menu', isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(key('link-row').first),
      isSemantics(
        label: 'Title b\nexample.com\nRead',
        value: '',
        isLink: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(key('link-row').last),
      isSemantics(label: 'Title a\nexample.com\nUnread', value: ''),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Open session Trip')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    tester.semantics.tap(find.semantics.byLabel('Open menu'));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel(RegExp('Title a')), findsNothing);
    expect(find.semantics.byLabel('Close menu'), findsOne);
    tester.semantics.tap(find.semantics.byLabel('Settings'));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Settings');
    // The hidden list is not in the tree of the screen reader.
    expect(find.semantics.byLabel(RegExp('Title a')), findsNothing);
    semantics.dispose();
  });

  testWidgets('GH136-AC9 in a session, a swipe from the edge goes back, and '
      'another swipe shows the buttons', (tester) async {
    ios();
    await show(tester, many);
    await tester.tap(key('session-label').first);
    await tester.pumpAndSettle();
    final row = tester.getRect(key('link-row').at(1));
    final safari = key('swipe-action-open-in-safari');

    await tester.dragFrom(Offset(60, row.center.dy), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Work');
    expect(safari, findsOneWidget);
    // The row is open: the edge still belongs to Back.
    await tester.dragFrom(Offset(5, row.center.dy), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Saved links');
    expect(safari, findsNothing);

    await tester.tap(key('session-label').first);
    await tester.pumpAndSettle();
    await tester.dragFrom(Offset(5, row.center.dy), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Saved links');
    expect(safari, findsNothing);

    await tester.tap(key('session-label').first);
    await tester.pumpAndSettle();
    await tester.dragFrom(Offset(300, row.center.dy), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(heading(tester), 'Work');
    expect(key('swipe-action-share'), findsOneWidget);
    expect(key('swipe-action-copy'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('GH136-AC10 a row shows the marker, the host, the session, the '
      'state, and the date', (tester) async {
    await show(tester, [
      saved(
        'a',
        host: 'www.typecase.example',
        tags: ['session:Trip', 'session:Work'],
      ),
      saved('b', host: 'typecase.example', minutes: 1, read: true),
      saved('c', host: 'tideline.example', minutes: 2),
      saved('d', host: 'typecase.example', minutes: 3, archived: true),
    ]);
    Finder row(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byKey(const ValueKey('link-swipe')),
    );
    Finder within(Finder row, String text) =>
        find.descendant(of: row, matching: find.text(text));
    Color mark(Finder row) {
      final box = tester.widget<Container>(
        find.descendant(of: row, matching: key('site-mark')),
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    for (final text in [
      'T',
      'www.typecase.example',
      'Work +1',
      'Unread',
      'Dec 1',
    ]) {
      expect(within(row('Title a'), text), findsOneWidget, reason: text);
    }
    expect(within(row('Title b'), 'Read'), findsOneWidget);
    final first = mark(row('Title a'));
    expect(mark(row('Title b')), first);
    expect(mark(row('Title c')), isNot(first));

    await tester.tap(key('session-label'));
    await tester.pumpAndSettle();
    expect(mark(row('Title a')), first);
    await goTo(tester, 'links');
    await tapKey(tester, 'open-archive');
    expect(mark(key('archived-row')), first);
  });
}
