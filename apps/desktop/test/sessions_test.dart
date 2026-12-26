/// GH-126: the Sessions view and the session label of the desktop app.
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_desktop/src/ui/sessions_view.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shad/shad.dart';

import 'support.dart';

// Before the clock of TestApp, as a change is always later than the save.
final day = DateTime.utc(2026, 12, 1, 10);

LinkState saved(
  String path, {
  int minutes = 0,
  List<String> tags = const [],
  bool archived = false,
}) {
  final link = Link.capture(
    url: 'https://example.com/$path',
    title: 'Title $path',
    savedAt: day.add(Duration(minutes: minutes)),
    source: LinkSource.chromeExtension,
  ).copyWith(tags: tags);
  return LinkState.created(
    archived ? link.archive(day.add(const Duration(hours: 1))) : link,
  );
}

void main() {
  final opened = <String>[];
  setUp(opened.clear);

  /// Shows the app after its first sync with [links] on the server.
  Future<TestApp> show(WidgetTester tester, List<LinkState> links) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = TestApp();
    await app.signInBefore();
    links.forEach(app.server.put);
    useBundledFonts();
    await tester.pumpWidget(
      AtodeDesktopApp(controller: app.controller, openUrl: opened.add),
    );
    await app.controller.load();
    await app.controller.syncNow();
    await tester.pumpAndSettle();
    // google_fonts loads Inter from the assets in real time. Wait for it,
    // so that no load ends after the test.
    for (var round = 0; round < 2; round++) {
      var done = false;
      void finish([Object? _]) => done = true;
      GoogleFonts.pendingFonts().then(finish, onError: finish);
      for (var i = 0; i < 400 && !done; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(done, isTrue, reason: 'the font loads did not end');
      await tester.pumpAndSettle();
    }
    return app;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  final work = [
    saved('a', minutes: 3, tags: ['x', 'session:Work', 'y']),
    saved('b', minutes: 2, tags: ['session:Work']),
    saved('c', minutes: 1, tags: ['session:Work'], archived: true),
  ];

  Future<TestApp> showWork(WidgetTester tester) async {
    final app = await show(tester, [
      ...work,
      saved('d', minutes: 9, tags: ['session:Trip']),
      saved('e', minutes: 8),
    ]);
    await tap(tester, 'open-sessions');
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    return app;
  }

  LinkState onServer(TestApp app, String path) =>
      app.server.states['https://example.com/$path']!;

  /// Runs the sync that follows a change.
  Future<void> syncAfterChange(WidgetTester tester, TestApp app) async {
    await app.timers.elapse(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  testWidgets('GH126-AC1 Sessions lists the name, the date, and the links of '
      'each session, newest first', (tester) async {
    await show(tester, [
      ...work,
      saved('d', minutes: 9, tags: ['session:Trip']),
      saved('e', minutes: 99, tags: ['dart']),
    ]);
    await tap(tester, 'open-sessions');

    final rows = find.byKey(const ValueKey('session-row'));
    expect(rows, findsNWidgets(2));
    String local(DateTime time) => time
        .toLocal()
        .toIso8601String()
        .substring(0, 16)
        .replaceFirst('T', ' ');
    for (final (i, name, facts) in [
      (0, 'Trip', '1 link · ${local(day.add(const Duration(minutes: 9)))}'),
      (1, 'Work', '3 links · ${local(day.add(const Duration(minutes: 3)))}'),
    ]) {
      expect(
        find.descendant(of: rows.at(i), matching: find.text(name)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows.at(i), matching: find.text(facts)),
        findsOneWidget,
      );
    }
    await tap(tester, 'sessions-back');
    expect(find.byKey(const Key('search')), findsOneWidget);
  });

  testWidgets('GH126-AC1 with no session, the view says how to make one', (
    tester,
  ) async {
    await show(tester, [saved('e')]);
    await tap(tester, 'open-sessions');
    expect(find.textContaining('No sessions yet.'), findsOneWidget);
  });

  testWidgets('GH126-AC1 an open view shows a session that a sync brings', (
    tester,
  ) async {
    final app = await show(tester, []);
    await tap(tester, 'open-sessions');
    app.server.put(saved('d', tags: ['session:Trip']));
    await app.controller.syncNow();
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);
  });

  testWidgets('GH126-AC2 a session shows its links, and a click opens one', (
    tester,
  ) async {
    await showWork(tester);
    expect(find.byKey(const ValueKey('link-tile')), findsNWidgets(3));
    expect(find.text('Title e'), findsNothing);
    // The archived link has a label and no check box.
    expect(find.text('Archived'), findsOneWidget);
    expect(find.byKey(const Key('check')), findsNothing);
    // Every row is in this session, so no row names it.
    expect(find.byKey(const Key('session-label')), findsNothing);

    await tester.tap(find.text('Title b'));
    await tester.pumpAndSettle();
    expect(opened, ['https://example.com/b']);
  });

  testWidgets('GH126-AC2 a large session loads in pages', (tester) async {
    final app = await show(tester, [
      for (var i = 0; i < 700; i++)
        saved('p$i', minutes: i, tags: ['session:Large']),
    ]);
    await tap(tester, 'open-sessions');
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    final sessions = app.controller.sessions;
    expect(sessions.window.length, 700);
    expect(sessions.window.loaded.length, lessThan(700));

    tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const Key('session-links')),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .jumpTo(1e9);
    await tester.pumpAndSettle();
    expect(find.text('Title p0'), findsOneWidget);
    await tester.pump(AnchoredList.settleTime);
  });

  testWidgets('GH126-AC2 "Open all" opens each link in the order of the '
      'list', (tester) async {
    await showWork(tester);
    await tap(tester, 'session-open-all');
    expect(opened, [
      for (final path in ['a', 'b', 'c']) 'https://example.com/$path',
    ]);
  });

  testWidgets('GH126-AC2 "Open all" asks first for more than 20 links', (
    tester,
  ) async {
    await show(tester, [
      for (var i = 0; i < 21; i++)
        saved('p$i', minutes: i, tags: ['session:Large']),
    ]);
    await tap(tester, 'open-sessions');
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    await tap(tester, 'session-open-all');
    expect(find.text('Open 21 links?'), findsOneWidget);
    await tap(tester, 'session-cancel');
    expect(opened, isEmpty);
    await tap(tester, 'session-open-all');
    await tap(tester, 'session-confirm');
    expect(opened, hasLength(21));
    expect(opened.first, 'https://example.com/p20');
  });

  testWidgets('GH126-AC2 "Archive all" asks, archives, and syncs', (
    tester,
  ) async {
    final app = await showWork(tester);
    await tap(tester, 'session-archive-all');
    expect(find.text('Archive 2 links?'), findsOneWidget);
    await tap(tester, 'session-cancel');
    expect(find.text('Archived'), findsOneWidget);

    await tap(tester, 'session-archive-all');
    await tap(tester, 'session-confirm');
    expect(find.text('Archived'), findsNWidgets(3));
    await syncAfterChange(tester, app);
    for (final path in ['a', 'b', 'c']) {
      expect(onServer(app, path).link.isArchived, isTrue, reason: path);
    }
    expect(onServer(app, 'e').link.isArchived, isFalse);
  });

  testWidgets('GH126-AC2 a rename shows the new name and syncs', (
    tester,
  ) async {
    final app = await showWork(tester);
    await tap(tester, 'session-rename');
    await tester.enterText(find.byKey(const Key('session-name')), ' Taxes ');
    await tap(tester, 'save-session-name');
    expect(find.byKey(const Key('session-name')), findsNothing);
    expect(find.text('Taxes'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-tile')), findsNWidgets(3));

    await syncAfterChange(tester, app);
    expect(onServer(app, 'a').link.tags, ['x', 'session:Taxes', 'y']);
    expect(onServer(app, 'c').link.tags, ['session:Taxes']);
    await tap(tester, 'session-back');
    expect(find.text('Taxes'), findsOneWidget);
    expect(find.text('Work'), findsNothing);
  });

  testWidgets('GH126-AC2 a refused name keeps the field open and shows the '
      'reason', (tester) async {
    final app = await showWork(tester);
    await tap(tester, 'session-rename');
    for (final (name, reason) in [
      ('  ', 'A name needs 1 to 100 characters.'),
      ('Trip', 'A session with this name exists.'),
    ]) {
      await tester.enterText(find.byKey(const Key('session-name')), name);
      await tap(tester, 'save-session-name');
      expect(find.text(reason), findsOneWidget);
    }
    expect(app.controller.unsynced, isEmpty);
  });

  testWidgets('GH126-AC2 "Remove session" asks, and the links stay', (
    tester,
  ) async {
    final app = await showWork(tester);
    await tap(tester, 'session-remove');
    expect(find.textContaining('The links stay in Atode.'), findsOneWidget);
    await tap(tester, 'session-confirm');
    // The list of sessions shows again.
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Work'), findsNothing);

    await syncAfterChange(tester, app);
    expect(onServer(app, 'a').link.tags, ['x', 'y']);
    expect(onServer(app, 'a').isDeleted, isFalse);
  });

  testWidgets('GH126-AC3 a click on the label opens the session', (
    tester,
  ) async {
    await show(tester, [
      saved('a', tags: ['x', 'session:Work']),
      saved('b', minutes: 1, tags: ['x']),
      saved('c', minutes: 2, tags: ['session:${'long name ' * 10}']),
    ]);
    final label = find.byKey(const Key('session-label'));
    expect(label, findsNWidgets(2));
    expect(tester.takeException(), isNull);
    // The label does not change the height of a row.
    expect({
      for (final tile in find.byKey(const ValueKey('link-tile')).evaluate())
        tile.size!.height,
    }, hasLength(1));
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('session-links')), findsOneWidget);
    expect(find.text('Title a'), findsOneWidget);
    expect(find.text('Title b'), findsNothing);
    // Back goes to the main list, not to the list of sessions.
    await tap(tester, 'session-back');
    expect(find.byKey(const Key('search')), findsOneWidget);
  });

  testWidgets('GH126-AC3 a screen reader can press the label', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, [
      saved('a', tags: ['session:Work']),
    ]);
    final node = tester.getSemantics(
      find.bySemanticsLabel('Open session Work'),
    );
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
  });

  testWidgets('GH126-AC4 the main list shows links with and without a '
      'session', (tester) async {
    await show(tester, [
      saved('a', tags: ['session:Work']),
      saved('b'),
    ]);
    expect(find.byKey(const ValueKey('link-tile')), findsNWidgets(2));
  });

  test('GH126-AC2 the browser gets one link at a time, in order', () async {
    final calls = <String>[];
    var running = 0;
    final browser = BrowserQueue(
      open: (url) async {
        expect(running++, 0);
        // The first command is the slowest one.
        await Future<void>.delayed(
          Duration(milliseconds: calls.isEmpty ? 9 : 0),
        );
        calls.add(url);
        running--;
        if (url == 'b') throw const FormatException('no browser');
      },
    );
    ['a', 'b', 'c'].forEach(browser.open);
    await browser.idle;
    expect(calls, ['a', 'b', 'c']);
  });

  testWidgets('GH126-AC1 the list needs no page of its own, so that a '
      'navigation can hold it', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await app.controller.load();
    await tester.pumpWidget(
      ShadApp(
        home: SessionsView(controller: app.controller, onOpen: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No sessions yet.'), findsOneWidget);
    expect(find.byKey(const Key('sessions-back')), findsNothing);
  });
}
