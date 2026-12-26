/// GH-135: the three destinations of the desktop app.
library;

import 'package:atode_desktop/src/navigation.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_desktop/src/ui/site_mark.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shad/shad.dart';

import 'show_app.dart';
import 'support.dart';

final tiles = find.byKey(const ValueKey('link-tile'));

String? heading(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('heading'))).data;

/// The layout that shows now.
String layout() => [
  for (final name in ['tabs', 'sidebar', 'drawer'])
    if (find.byKey(Key('navigation-$name')).evaluate().isNotEmpty) name,
].single;

ScrollPosition position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('links'), skipOffstage: false),
        matching: find.byType(Scrollable, skipOffstage: false),
        skipOffstage: false,
      ),
    )
    .position;

void main() {
  final many = [
    for (var i = 0; i < 40; i++)
      savedLink('field-$i', minutes: i, tags: [if (i.isEven) 'session:Work']),
    savedLink('other', minutes: 99),
  ];

  /// A filtered list with a place and a selected link.
  Future<TestApp> filtered(WidgetTester tester, {double width = 1200}) async {
    final app = await showApp(tester, links: many, size: Size(width, 800));
    await tester.enterText(find.byKey(const Key('search')), 'field');
    await tester.pumpAndSettle();
    expect(app.controller.window.length, 40);
    position(tester).jumpTo(1000);
    await tester.pumpAndSettle();
    await tester.pump(AnchoredList.settleTime);
    await tester.tap(tiles.at(2));
    await tester.pumpAndSettle();
    expect(find.byType(LinkDetails), findsOneWidget);
    return app;
  }

  testWidgets('GH133-AC12 the query, the selection, the place, the details, '
      'and the keys stay after a trip to Sessions and Settings', (
    tester,
  ) async {
    final app = await filtered(tester);
    final selected = app.controller.selected;
    final states = {...app.server.states};
    final place = position(tester).pixels;
    expect(place, 1000);

    await tapKey(tester, 'open-sessions');
    expect(heading(tester), 'Sessions');
    expect(find.byKey(const Key('search')), findsNothing);
    // Opening a session changes no saved link.
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('session-links')), findsOneWidget);
    await tapKey(tester, 'open-settings');
    expect(heading(tester), 'Settings');
    await tapKey(tester, 'open-links');

    expect(heading(tester), 'Saved links');
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('search')))
          .controller!
          .text,
      'field',
    );
    expect(app.controller.query, 'field');
    expect(position(tester).pixels, place);
    expect(app.controller.selected, selected);
    expect(find.byType(LinkDetails), findsOneWidget);
    expect(app.server.states, states);
    expect(app.controller.unsynced, isEmpty);

    final at = app.controller.window.loadedIndexOf(selected!)!;
    Future<int> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      return app.controller.window.loadedIndexOf(app.controller.selected!)!;
    }

    expect(await press(LogicalKeyboardKey.arrowDown), at + 1);
    expect(await press(LogicalKeyboardKey.keyJ), at + 2);
    expect(await press(LogicalKeyboardKey.arrowUp), at + 1);
    expect(await press(LogicalKeyboardKey.keyK), at);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reader')), findsOneWidget);
  });

  testWidgets('GH133-AC12 the open reader and its keys stay after a trip to '
      'Settings', (tester) async {
    final app = await showApp(tester, links: many);
    await tester.tap(tiles.first);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tapKey(tester, 'open-settings');
    // A key in Settings does not reach the hidden reader.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(app.controller.reader, isNotNull);
    await tapKey(tester, 'open-links');
    expect(find.byKey(const Key('reader')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reader')), findsNothing);
    expect(find.byType(LinkDetails), findsOneWidget);
  });

  testWidgets('GH135-AC1 each destination shows its content, and the actions '
      'stay', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await showApp(tester, links: many);
    for (final (destination, content) in [
      (Destination.sessions, const ValueKey('session-row')),
      (Destination.settings, const Key('mcp-switch')),
      (Destination.links, const Key('search')),
    ]) {
      await tapKey(tester, 'open-${destination.name}');
      expect(heading(tester), destination.label);
      expect(find.byKey(content), findsOneWidget);
      for (final other in Destination.values) {
        expect(
          tester.getSemantics(find.byKey(Key('open-${other.name}'))),
          isSemantics(
            label: other.label,
            isButton: true,
            hasTapAction: true,
            hasSelectedState: true,
            isSelected: other == destination,
          ),
        );
      }
      final calls = app.server.calls;
      await tapKey(tester, 'sync-now');
      expect(app.server.calls, greaterThan(calls));
      await tapKey(tester, 'save-link');
      expect(find.byType(SaveDialog), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
    semantics.dispose();
  });

  testWidgets('GH135-AC1 the count is the number of links of the list, and '
      'it stays hidden while the server has more', (tester) async {
    await showApp(
      tester,
      links: [for (var i = 0; i < 1200; i++) savedLink('field-$i', minutes: i)],
    );
    String? count() => tester
        .widgetList<Text>(find.byKey(const Key('count')))
        .firstOrNull
        ?.data;
    expect(count(), '1,200');
    await tester.enterText(find.byKey(const Key('search')), 'field');
    await tester.pumpAndSettle();
    expect(count(), isNull);
    await tester.enterText(find.byKey(const Key('search')), 'field-119');
    await tester.pumpAndSettle();
    expect(count(), '11');
  });

  test('GH135-AC3 the sidebar leaves at least 800 pixels for the panes', () {
    const wide = AtodeNavigationTokens.wide;
    for (var width = 300.0; width < 2400; width++) {
      final shown = NavigationLayout.of(width, WideLayout.sidebar);
      final tabs = NavigationLayout.of(width, WideLayout.tabs);
      expect(tabs == NavigationLayout.drawer, width < wide);
      expect(shown == NavigationLayout.drawer, width < wide);
      expect(
        shown == NavigationLayout.sidebar,
        width - railWidth(width) >= wide,
        reason: '$width',
      );
    }
    expect(
      NavigationLayout.of(1005, WideLayout.sidebar),
      NavigationLayout.sidebar,
    );
    expect(
      NavigationLayout.of(1004, WideLayout.sidebar),
      NavigationLayout.tabs,
    );
    expect(
      [railWidth(1005), railWidth(1200), railWidth(1440)],
      [205, 216, 252],
    );
  });

  testWidgets('GH135-AC3 a window that shrinks and grows keeps the list, the '
      'query, and the selection', (tester) async {
    final app = await filtered(tester);
    await app.controller.setWideLayout(WideLayout.sidebar);
    await tester.pumpAndSettle();
    final selected = app.controller.selected;
    final place = position(tester).pixels;
    for (final (width, expected) in [
      (1440.0, 'sidebar'),
      (1005.0, 'sidebar'),
      (1004.0, 'tabs'),
      (800.0, 'tabs'),
      (799.0, 'drawer'),
      (640.0, 'drawer'),
      (1004.0, 'tabs'),
      (1440.0, 'sidebar'),
    ]) {
      await resize(tester, width);
      expect(tester.takeException(), isNull, reason: '$width');
      expect(layout(), expected, reason: '$width');
      expect(position(tester).pixels, place, reason: '$width');
      expect(app.controller.selected, selected);
      expect(app.controller.query, 'field');
      final list = tester.getSize(find.byKey(const Key('links'))).width;
      final details = tester.getSize(find.byType(LinkDetails)).width;
      if (width >= 800) {
        expect(list, greaterThanOrEqualTo(479), reason: '$width');
        expect(details, greaterThanOrEqualTo(319), reason: '$width');
      }
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(app.controller.selected, isNot(selected));
  });

  testWidgets('GH135-AC4 the choice of the sidebar stays after a start', (
    tester,
  ) async {
    final app = await showApp(tester);
    expect(layout(), 'tabs');
    await tapKey(tester, 'open-settings');
    await tapKey(tester, 'layout-sidebar');
    expect(layout(), 'sidebar');
    expect(heading(tester), 'Settings');

    final next = TestApp();
    next.area.values.addAll(app.area.values);
    await showApp(tester, app: next);
    expect(layout(), 'sidebar');
    await tapKey(tester, 'open-settings');
    await tapKey(tester, 'layout-tabs');
    expect(layout(), 'tabs');
  });

  testWidgets('GH135-AC4 a stored value that is not valid gives the tabs', (
    tester,
  ) async {
    for (final value in ['drawer', 7, null]) {
      final app = TestApp();
      app.area.values[WideLayoutStore.storageKey] = value;
      await showApp(tester, app: app);
      expect(layout(), 'tabs', reason: '$value');
    }
  });

  testWidgets('GH135-AC5 the drawer works with the keyboard', (tester) async {
    await showApp(tester, size: const Size(640, 700));
    bool menuFocused() => Focus.of(
      tester.element(
        find.descendant(
          of: find.byKey(const Key('open-menu')),
          matching: find.byType(Icon),
        ),
      ),
    ).hasPrimaryFocus;
    final drawer = find.byKey(const Key('drawer'));
    expect(drawer, findsNothing);
    for (var i = 0; i < 20 && !menuFocused(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(menuFocused(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(drawer, findsOneWidget);
    // The focus stays in the drawer.
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.byElementPredicate(
            (element) => element == FocusManager.instance.primaryFocus!.context,
          ),
          matching: drawer,
        ),
        findsOneWidget,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(drawer, findsNothing);
    expect(menuFocused(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tapKey(tester, 'open-sessions');
    expect(drawer, findsNothing);
    expect(heading(tester), 'Sessions');

    await tapKey(tester, 'open-menu');
    expect(drawer, findsOneWidget);
    await resize(tester, 900);
    expect(drawer, findsNothing);
    expect(layout(), 'tabs');
    expect(heading(tester), 'Sessions');
  });

  testWidgets('GH135-AC6 a session label opens the session in Sessions, and '
      'Back returns to the same list', (tester) async {
    await filtered(tester);
    final place = position(tester).pixels;
    await tester.tap(find.byKey(const Key('session-label')).first);
    await tester.pumpAndSettle();
    expect(heading(tester), 'Work');
    expect(find.byKey(const Key('session-links')), findsOneWidget);
    expect(find.byKey(const Key('open-links')), findsOneWidget);
    await tapKey(tester, 'session-back');
    expect(heading(tester), 'Saved links');
    expect(position(tester).pixels, place);

    // From the list of sessions, Back returns to that list.
    await tapKey(tester, 'open-sessions');
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'session-back');
    expect(heading(tester), 'Sessions');

    // The destination always starts at the list.
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'open-sessions');
    expect(heading(tester), 'Sessions');
  });

  testWidgets('GH135-AC7 a row shows the marker, the host, the session, the '
      'state, and the date', (tester) async {
    await showApp(
      tester,
      links: [
        savedLink('a', host: 'www.typecase.example', tags: ['session:Work']),
        savedLink('b', host: 'typecase.example', tags: ['session:Work']),
        savedLink('c', host: 'tideline.example'),
      ],
    );
    Finder row(String title) =>
        find.ancestor(of: find.text(title), matching: tiles);
    Color mark(String title) {
      final box = tester.widget<Container>(
        find.descendant(
          of: find.descendant(of: row(title), matching: find.byType(SiteMark)),
          matching: find.byType(Container),
        ),
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    for (final text in ['T', 'www.typecase.example', 'Work', 'Unread']) {
      expect(
        find.descendant(of: row('Title a'), matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    expect(find.text('Dec 1'), findsNWidgets(3));
    final first = mark('Title a');
    expect(mark('Title b'), first);
    expect(mark('Title c'), isNot(first));

    // A narrow list keeps the dot and hides the text.
    await resize(tester, 500);
    expect(tester.takeException(), isNull);
    expect(find.text('Dec 1'), findsNothing);
    expect(find.text('Unread'), findsOneWidget, reason: 'only the filter');
    expect(find.byKey(const Key('state-unread')), findsNWidgets(3));

    await resize(tester, 1200);
    await tester.tap(find.byKey(const Key('session-label')).first);
    await tester.pumpAndSettle();
    expect(mark('Title a'), first);
  });

  test('GH135-AC7 the marker has the color that the web app gives', () {
    // The rule of apps/web/lib/src/navigation_icons.dart: a hash of the
    // host without "www.", modulo 8.
    const tokens = AtodeNavigationTokens(Brightness.light);
    // 't' is 116 and 116 % 8 is 4. 'a' is 97 and 97 % 8 is 1.
    expect(siteHue('t', tokens), tokens.rose);
    expect(siteHue('www.a', tokens), tokens.blue);
  });
}
