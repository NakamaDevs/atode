/// GH-126: the Sessions view, the session label, and the tag filter of the
/// mobile app.
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_mobile/src/ui/sessions_view.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shad/shad.dart';

import 'support.dart';

final day = DateTime.utc(2026, 12, 1, 10);

LinkState saved(
  String path, {
  int minutes = 0,
  List<String> tags = const [],
  bool archived = false,
  String? url,
}) {
  final link = Link.capture(
    url: url ?? 'https://example.com/$path',
    title: 'Title $path',
    savedAt: day.add(Duration(minutes: minutes)),
    source: LinkSource.chromeExtension,
  ).copyWith(tags: tags);
  return LinkState.created(
    archived ? link.archive(day.add(const Duration(hours: 1))) : link,
  );
}

void main() {
  late FakeServer server;
  late MobileController controller;
  final opened = <String>[];

  /// The answer of the system to an open call.
  var opens = true;

  setUp(() {
    server = FakeServer();
    opened.clear();
    opens = true;
  });

  /// Shows the app on a phone after its first sync with [links].
  Future<void> show(WidgetTester tester, List<LinkState> links) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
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
        openLink: (url) async {
          opened.add('$url');
          return opens;
        },
      ),
    );
    await settleSync(tester);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  Future<void> openSession(WidgetTester tester, String name) async {
    await goTo(tester, 'sessions');
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  Finder inKey(String key, Finder matching) =>
      find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

  List<String> serverTags(String path) =>
      server.states['https://example.com/$path']!.link.tags;

  String local(DateTime time) =>
      time.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  testWidgets('GH126-AC1 Sessions lists the name, the date, and the links of '
      'each session, newest first', (tester) async {
    await show(tester, [
      saved('a', tags: ['session:Old']),
      saved('b', minutes: 5, tags: ['session:New']),
      saved('c', minutes: 9, tags: ['session:New'], archived: true),
      saved('d', minutes: 20),
    ]);
    await goTo(tester, 'sessions');
    final rows = find.byKey(const ValueKey('session-row'));
    expect(rows, findsNWidgets(2));
    Finder row(int i, String text) =>
        find.descendant(of: rows.at(i), matching: find.text(text));
    expect(row(0, 'New'), findsOneWidget);
    final newest = local(day.add(const Duration(minutes: 9)));
    expect(row(0, '2 links · $newest'), findsOneWidget);
    expect(row(1, 'Old'), findsOneWidget);
    expect(row(1, '1 link · ${local(day)}'), findsOneWidget);

    await goTo(tester, 'links');
    expect(find.byKey(const ValueKey('links')), findsOneWidget);
  });

  testWidgets('GH126-AC1 with no session, the view says how to make one', (
    tester,
  ) async {
    await show(tester, [saved('a')]);
    await goTo(tester, 'sessions');
    expect(find.textContaining('No sessions yet.'), findsOneWidget);
  });

  testWidgets('GH126-AC1 an open view shows a session that a sync brings', (
    tester,
  ) async {
    await show(tester, [saved('a')]);
    await goTo(tester, 'sessions');
    server.put(saved('b', tags: ['session:Fresh']));
    final sync = controller.sync();
    await settleSync(tester);
    await sync;
    await tester.pumpAndSettle();
    expect(find.text('Fresh'), findsOneWidget);
  });

  testWidgets('GH126-AC1 the list needs no page of its own, so that a '
      'navigation can hold it', (tester) async {
    controller = controllerFor(memoryArea());
    await pumpApp(
      tester,
      ShadApp(
        home: SessionsView(controller: controller, onOpen: (_) {}),
      ),
    );
    expect(find.textContaining('No sessions yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sessions-back')), findsNothing);
  });

  testWidgets('GH126-AC2 a session shows its links, and a tap opens one', (
    tester,
  ) async {
    await show(tester, [
      saved('a', tags: ['session:Work']),
      saved('b', minutes: 1, tags: ['session:Work'], archived: true),
      saved('c', minutes: 2),
    ]);
    await openSession(tester, 'Work');
    expect(inKey('session-links', find.text('Title a')), findsOneWidget);
    expect(inKey('session-links', find.text('Title b')), findsOneWidget);
    expect(inKey('session-links', find.text('Title c')), findsNothing);
    expect(inKey('session-links', find.text('Archived')), findsOneWidget);
    // The page is the session, so a row does not name it.
    expect(
      inKey('session-links', find.byKey(const ValueKey('session-label'))),
      findsNothing,
    );
    await tester.tap(find.text('Title a'));
    await tester.pumpAndSettle();
    expect(opened, ['https://example.com/a']);
  });

  testWidgets('GH126-AC2 a large session loads in pages', (tester) async {
    await show(tester, [
      for (var i = 0; i < 400; i++)
        saved('$i', minutes: i, tags: ['session:Big']),
    ]);
    await openSession(tester, 'Big');
    expect(controller.sessions.window.length, 400);
    expect(controller.sessions.window.hasAll, isFalse);
    expect(
      find.byKey(const ValueKey('link-row')).evaluate().length,
      lessThan(60),
    );
  });

  testWidgets('GH126-AC2 "Open all" opens the first link, and then the next '
      'one with each tap', (tester) async {
    await show(tester, [
      for (var i = 0; i < 3; i++)
        saved('$i', minutes: i, tags: ['session:Work']),
    ]);
    await openSession(tester, 'Work');
    expect(find.text('Open all (3)'), findsOneWidget);
    await tap(tester, 'session-open-all');
    // The browser is in front now. Nothing else opens until a tap.
    expect(opened, ['https://example.com/2']);
    expect(find.text('Open next (2 of 3)'), findsOneWidget);

    // The person comes back.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settleSync(tester);
    expect(find.text('Open next (2 of 3)'), findsOneWidget);
    await tap(tester, 'session-open-all');
    expect(find.text('Open next (3 of 3)'), findsOneWidget);
    await tap(tester, 'session-open-all');
    expect(opened, [
      for (final i in [2, 1, 0]) 'https://example.com/$i',
    ]);
    // Every link was open, so the button starts again.
    expect(find.text('Open all (3)'), findsOneWidget);
  });

  testWidgets('GH126-AC2 "Open next" keeps its order when a link comes '
      'during it', (tester) async {
    await show(tester, [
      for (var i = 0; i < 2; i++)
        saved('$i', minutes: i, tags: ['session:Work']),
    ]);
    await openSession(tester, 'Work');
    await tap(tester, 'session-open-all');
    server.put(saved('new', minutes: 9, tags: ['session:Work']));
    final sync = controller.sync();
    await settleSync(tester);
    await sync;
    await tester.pumpAndSettle();
    expect(controller.sessions.window.length, 3);
    expect(find.text('Open next (2 of 2)'), findsOneWidget);
    await tap(tester, 'session-open-all');
    expect(opened, ['https://example.com/1', 'https://example.com/0']);
  });

  testWidgets('GH126-AC2 a link that does not open shows a message and stays '
      'the next one', (tester) async {
    await show(tester, [
      for (var i = 0; i < 2; i++)
        saved('$i', minutes: i, tags: ['session:Work']),
    ]);
    await openSession(tester, 'Work');
    opens = false;
    await tap(tester, 'session-open-all');
    expect(find.byKey(const ValueKey('open-link-error')), findsOneWidget);
    expect(find.text('Open next (1 of 2)'), findsOneWidget);
    opens = true;
    await tap(tester, 'session-open-all');
    expect(opened, ['https://example.com/1', 'https://example.com/1']);
    expect(find.text('Open next (2 of 2)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('GH126-AC2 a link that the app never opens does not stop the '
      'next one', (tester) async {
    await show(tester, [
      saved('0', tags: ['session:Work']),
      saved(
        'space',
        minutes: 1,
        tags: ['session:Work'],
        // The store takes a URL with a space, but the app does not open it.
        url: 'https://example.com/a b',
      ),
    ]);
    await openSession(tester, 'Work');
    await tap(tester, 'session-open-all');
    expect(opened, isEmpty);
    expect(find.text('Atode opens only web links.'), findsOneWidget);
    expect(find.text('Open next (2 of 2)'), findsOneWidget);
    await tap(tester, 'session-open-all');
    expect(opened, ['https://example.com/0']);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('GH126-AC2 "Archive all" asks, archives, and syncs', (
    tester,
  ) async {
    await show(tester, [
      saved('a', tags: ['session:Work']),
      saved('b', tags: ['session:Work']),
      saved('c', tags: ['session:Work'], archived: true),
    ]);
    await openSession(tester, 'Work');
    await tap(tester, 'session-archive-all');
    expect(find.text('Archive 2 links?'), findsOneWidget);
    await tap(tester, 'session-cancel');
    expect(server.states['https://example.com/a']!.link.isArchived, isFalse);

    await tap(tester, 'session-archive-all');
    await tap(tester, 'session-confirm');
    await settleSync(tester);
    for (final path in ['a', 'b']) {
      expect(
        server.states['https://example.com/$path']!.link.isArchived,
        isTrue,
      );
    }
    expect(inKey('session-links', find.text('Archived')), findsNWidgets(3));
  });

  testWidgets('GH126-AC2 a rename shows the new name and syncs', (
    tester,
  ) async {
    await show(tester, [
      saved('a', tags: ['x', 'session:Work', 'y']),
      saved('b', tags: ['session:Other']),
    ]);
    await openSession(tester, 'Work');
    await tap(tester, 'session-rename');
    await tester.enterText(find.byKey(const ValueKey('session-name')), ' Tax ');
    await tap(tester, 'save-session-name');
    await settleSync(tester);
    expect(find.byKey(const ValueKey('session-name')), findsNothing);
    expect(find.text('Tax'), findsOneWidget);
    expect(serverTags('a'), ['x', 'session:Tax', 'y']);
    expect(serverTags('b'), ['session:Other']);
  });

  testWidgets('GH126-AC2 a refused name keeps the field open and shows the '
      'reason', (tester) async {
    await show(tester, [
      saved('a', tags: ['session:Work']),
      saved('b', tags: ['session:Other']),
    ]);
    await openSession(tester, 'Work');
    await tap(tester, 'session-rename');
    final field = find.byKey(const ValueKey('session-name'));
    await tester.enterText(field, '  ');
    await tap(tester, 'save-session-name');
    expect(find.text('A name needs 1 to 100 characters.'), findsOneWidget);
    await tester.enterText(field, 'Other');
    await tap(tester, 'save-session-name');
    expect(find.text('A session with this name exists.'), findsOneWidget);
    expect(field, findsOneWidget);
    expect(serverTags('a'), ['session:Work']);
  });

  testWidgets('GH126-AC2 "Remove session" asks, and the links stay', (
    tester,
  ) async {
    await show(tester, [
      saved('a', tags: ['x', 'session:Work', 'y']),
    ]);
    await openSession(tester, 'Work');
    await tap(tester, 'session-remove');
    expect(find.textContaining('The links stay in Atode.'), findsOneWidget);
    await tap(tester, 'session-confirm');
    await settleSync(tester);
    expect(serverTags('a'), ['x', 'y']);
    expect(find.textContaining('No sessions yet.'), findsOneWidget);
    await goTo(tester, 'links');
    expect(find.text('Title a'), findsOneWidget);
  });

  testWidgets('GH126-AC3 a tap on the label opens the session, not the link', (
    tester,
  ) async {
    await show(tester, [
      saved('a', tags: ['session:Work', 'other']),
      saved('b', minutes: 1),
    ]);
    expect(find.byKey(const ValueKey('session-label')), findsOneWidget);
    await tap(tester, 'session-label');
    expect(opened, isEmpty);
    expect(inKey('session-links', find.text('Title a')), findsOneWidget);
    await tap(tester, 'session-back');
    expect(find.text('Title b'), findsOneWidget);
  });

  testWidgets('GH126-AC3 the label is large enough to tap, and a screen '
      'reader can press it', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, [
      saved('a', tags: ['session:${'A long name ' * 8}']),
    ]);
    final label = find.bySemanticsLabel(RegExp('^Open session A long name'));
    expect(
      tester
          .getSemantics(label)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    expect(tester.getSize(label).height, greaterThanOrEqualTo(48));
    // A long name leaves most of the row to the title.
    expect(tester.getSize(label).width, lessThan(195));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('GH126-AC3 the label shows the full default name of a '
      'session', (tester) async {
    await show(tester, [
      saved('a', tags: ['session:2026-12-14-080200']),
    ]);
    final name = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byKey(const ValueKey('session-label')),
        matching: find.descendant(
          of: find.text('2026-12-14-080200'),
          matching: find.byType(RichText),
        ),
      ),
    );
    expect(name.didExceedMaxLines, isFalse);
  });

  testWidgets('GH126-AC3 the label fits in its row with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await show(tester, [
      saved('a', tags: ['session:Work']),
      saved('b', minutes: 1),
    ]);
    expect(tester.takeException(), isNull);
    await tap(tester, 'session-label');
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('session-links')), findsOneWidget);
  });

  testWidgets('GH126-AC4 the main list shows links with and without a '
      'session', (tester) async {
    await show(tester, [
      saved('a', tags: ['session:Work']),
      saved('b'),
    ]);
    expect(find.byKey(const ValueKey('link-row')), findsNWidgets(2));
  });

  group('GH126-AC5 the tag filter', () {
    Future<void> filter(WidgetTester tester, String tags) async {
      await tap(tester, 'open-filter');
      await tester.enterText(find.byKey(const ValueKey('filter-tags')), tags);
      await tap(tester, 'apply-filter');
    }

    final links = [
      saved('a', tags: ['work', 'later']),
      saved('b', minutes: 1, tags: ['work']),
      saved('c', minutes: 2, tags: ['workshop']),
      saved('d', minutes: 3, tags: ['work', 'later'], archived: true),
    ];

    testWidgets('shows only the links with the tag, and all links again '
        'after it goes', (tester) async {
      await show(tester, links);
      await filter(tester, 'work');
      expect(find.text('Title a'), findsOneWidget);
      expect(find.text('Title b'), findsOneWidget);
      expect(find.text('Title c'), findsNothing);
      expect(find.text('Title d'), findsNothing);
      expect(find.text('Tag: work'), findsOneWidget);

      await tap(tester, 'clear-filter');
      expect(find.byKey(const ValueKey('link-row')), findsNWidgets(3));
      expect(find.text('Tag: work'), findsNothing);
    });

    testWidgets('needs each tag of the filter', (tester) async {
      await show(tester, links);
      await filter(tester, ' work , later, ');
      expect(find.text('Title a'), findsOneWidget);
      expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
      expect(find.text('Tags: work, later'), findsOneWidget);
    });

    testWidgets('stays after a sync, and can find nothing', (tester) async {
      await show(tester, links);
      await filter(tester, 'none');
      expect(find.text('No links with this tag.'), findsOneWidget);
      server
        ..put(saved('e', minutes: 8, tags: ['none']))
        ..put(saved('f', minutes: 9));
      final sync = controller.sync();
      await settleSync(tester);
      await sync;
      await tester.pumpAndSettle();
      expect(find.text('Title e'), findsOneWidget);
      expect(find.text('Title f'), findsNothing);
    });

    testWidgets('an empty field clears the filter', (tester) async {
      await show(tester, links);
      await filter(tester, 'work');
      await filter(tester, '');
      expect(find.byKey(const ValueKey('link-row')), findsNWidgets(3));
    });

    testWidgets('does not change the stored place of the full list', (
      tester,
    ) async {
      await show(tester, [
        for (var i = 0; i < 300; i++)
          saved('$i', minutes: i, tags: [if (i.isEven) 'even']),
      ]);
      ScrollPosition position() => tester
          .state<ScrollableState>(inKey('links', find.byType(Scrollable)))
          .position;
      Future<void> scrollTo(double pixels) async {
        position().jumpTo(pixels);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }

      await scrollTo(5000);
      final place = position().pixels;
      await filter(tester, 'even');
      expect(position().pixels, 0);
      await scrollTo(1000);
      await tap(tester, 'clear-filter');
      expect(position().pixels, closeTo(place, 1));
      await tester.pump(AnchoredList.settleTime);
      await tester.pumpAndSettle();
    });
  });
}
