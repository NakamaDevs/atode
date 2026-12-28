import 'dart:async';
import 'dart:io';

import 'package:atode_cli/atode_cli.dart' show ArticleReadStatus;
import 'package:atode_client/atode_client.dart'
    show ServerpodClientUnknownHttpException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/reader.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_desktop/src/ui/reader_view.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:shad/shad.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'support.dart';

const url = 'https://example.com/synthetic-reader';

/// A synthetic link with GoodLinks data in the GH-41 shape.
LinkState readerLink({List<String> tags = const [], String padding = ''}) =>
    LinkState.created(
      Link(
        url: url,
        normalizedUrl: url,
        title: 'A synthetic long read',
        savedAt: DateTime.utc(2026, 12, 1, 8),
        source: LinkSource.manual,
        tags: tags,
        customAttributes: {
          'goodlinks': {
            'source': 'goodlinks',
            'importedAt': '2026-12-14T00:00:00.000Z',
            'fields': {
              'summary': 'A synthetic summary of the long read.',
              'author': 'Synthetic Author',
              'wordCount': 1150,
              if (padding.isNotEmpty) 'padding': padding,
            },
            'highlights': [
              {
                'id': 'h1',
                'content': 'A synthetic highlight.',
                'note': 'A synthetic note.',
                'createdAt': 1765000100,
              },
            ],
          },
        },
      ),
    );

const article = '''
# The synthetic heading

The first synthetic paragraph of the article.

> A synthetic quote.

- A synthetic list item
''';

Future<void> showApp(WidgetTester tester, TestApp app) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  useBundledFonts();
  await tester.pumpWidget(
    AtodeDesktopApp(controller: app.controller, openUrl: (_) {}),
  );
  await app.controller.load();
  await tester.pumpAndSettle();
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
  }
  await tester.pumpAndSettle();
}

/// Shows the app with the synthetic link synced, and opens its reader.
Future<TestApp> openReader(
  WidgetTester tester, {
  bool withArticle = true,
  Map<String, Object?>? settings,
  LinkState? link,
}) async {
  final app = TestApp();
  await app.signInBefore();
  app.server.put(link ?? readerLink());
  if (withArticle) app.server.articles[url] = article;
  if (settings != null) {
    app.area.values[ReaderSettingsStore.storageKey] = settings;
  }
  await showApp(tester, app);
  await app.controller.syncNow();
  await tester.pumpAndSettle();
  await tester.tap(find.text('A synthetic long read'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('details-reader')));
  await tester.pumpAndSettle();
  return app;
}

TextStyle styleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

void main() {
  testWidgets('GH73-AC4 GH73-AC6 the reader shows the facts, the '
      'highlights, and the article as plain blocks', (tester) async {
    final app = await openReader(tester);
    expect(find.byKey(const Key('reader')), findsOneWidget);
    expect(find.byKey(const Key('link-tile')), findsNothing);
    expect(find.text('A synthetic long read'), findsOneWidget);
    expect(
      find.text('Synthetic Author · 1150 words · 5 min read'),
      findsOneWidget,
    );
    expect(find.text('A synthetic summary of the long read.'), findsOneWidget);
    expect(find.text('Highlights'), findsOneWidget);
    expect(find.text('A synthetic highlight.'), findsOneWidget);
    expect(find.text('A synthetic note.'), findsOneWidget);
    expect(find.text('The synthetic heading'), findsOneWidget);
    expect(
      find.text('The first synthetic paragraph of the article.'),
      findsOneWidget,
    );
    expect(find.text('A synthetic quote.'), findsOneWidget);
    expect(find.text('• A synthetic list item'), findsOneWidget);
    expect(find.textContaining('#'), findsNothing);

    await tester.tap(find.byKey(const Key('reader-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reader')), findsNothing);
    expect(app.controller.selected, url);
    expect(find.byKey(const Key('details-reader')), findsOneWidget);
  });

  testWidgets('GH73-AC5 with no article text, the reader says so and shows '
      'the facts', (tester) async {
    await openReader(tester, withArticle: false);
    expect(
      find.text('Atode has no text of this article. Open the link to read it.'),
      findsOneWidget,
    );
    expect(find.text('A synthetic highlight.'), findsOneWidget);
  });

  testWidgets('GH73-AC7 the reading settings change the text and stay', (
    tester,
  ) async {
    final app = await openReader(tester);
    const paragraph = 'The first synthetic paragraph of the article.';
    expect(styleOf(tester, paragraph).fontFamily, 'Georgia');
    expect(styleOf(tester, paragraph).fontSize, 18);

    await tester.tap(find.text('Sans'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader-larger')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader-larger')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wide'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(styleOf(tester, paragraph).fontFamily, isNot('Georgia'));
    expect(styleOf(tester, paragraph).fontSize, 22);
    expect(find.text('22 pt'), findsOneWidget);
    final column = tester.widget<ConstrainedBox>(
      find.byKey(const Key('reader-column')),
    );
    expect(column.constraints.maxWidth, 820);
    final page = tester.widget<ColoredBox>(
      find.byKey(const Key('reader-page')),
    );
    expect(page.color, atodeDarkTheme.colorScheme.background);
    expect(app.area.values[ReaderSettingsStore.storageKey], {
      'font': 'sans',
      'size': 22,
      'width': 'wide',
      'theme': 'dark',
    });
  });

  testWidgets('GH73-AC7 stored settings apply after a new start', (
    tester,
  ) async {
    await openReader(
      tester,
      settings: {
        'font': 'mono',
        'size': 14,
        'width': 'narrow',
        'theme': 'light',
      },
    );
    const paragraph = 'The first synthetic paragraph of the article.';
    expect(styleOf(tester, paragraph).fontFamily, 'Menlo');
    expect(styleOf(tester, paragraph).fontSize, 14);
    final column = tester.widget<ConstrainedBox>(
      find.byKey(const Key('reader-column')),
    );
    expect(column.constraints.maxWidth, 560);
    final page = tester.widget<ColoredBox>(
      find.byKey(const Key('reader-page')),
    );
    expect(page.color, atodeLightTheme.colorScheme.background);
  });

  group('step 2: the keyboard', () {
    Future<TestApp> threeLinks(WidgetTester tester) async {
      final app = TestApp();
      await app.signInBefore();
      for (final (path, minute) in [('one', 3), ('two', 2), ('three', 1)]) {
        app.server.put(
          LinkState.created(
            Link(
              url: 'https://example.com/$path',
              normalizedUrl: 'https://example.com/$path',
              title: 'Synthetic $path',
              savedAt: DateTime.utc(2026, 12, 1, 8, minute),
              source: LinkSource.manual,
            ),
          ),
        );
      }
      await showApp(tester, app);
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Synthetic one'));
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets('GH73-AC10 Down, j, and k move the selection, and Return '
        'opens the reader', (tester) async {
      final app = await threeLinks(tester);
      expect(app.controller.selected, 'https://example.com/one');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(app.controller.selected, 'https://example.com/two');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pumpAndSettle();
      expect(app.controller.selected, 'https://example.com/three');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pumpAndSettle();
      expect(app.controller.selected, 'https://example.com/three');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pumpAndSettle();
      expect(app.controller.selected, 'https://example.com/two');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(app.controller.selected, 'https://example.com/one');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reader')), findsOneWidget);
      expect(app.controller.reader!.link.url, 'https://example.com/one');
    });

    testWidgets('GH73-AC11 a key in the search field of the list does not '
        'move the selection', (tester) async {
      final app = await threeLinks(tester);
      await tester.tap(find.byKey(const Key('search')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(app.controller.selected, 'https://example.com/one');
      expect(find.byKey(const Key('reader')), findsNothing);
    });

    testWidgets('GH73-AC12 Command-= makes the text larger, and Escape '
        'closes the reader', (tester) async {
      final app = await openReader(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(app.controller.readerSettings.size, 22);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(app.controller.readerSettings.size, 20);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reader')), findsNothing);
      expect(app.controller.selected, url);
    });
  });

  group('step 2: search in the text', () {
    /// A link whose summary, highlight, note, and article each have
    /// "synthetic" one time, and whose title does not.
    Future<TestApp> searchable(WidgetTester tester) async {
      final app = TestApp();
      await app.signInBefore();
      app.server.put(
        LinkState.created(
          Link(
            url: url,
            normalizedUrl: url,
            title: 'A long read',
            savedAt: DateTime.utc(2026, 12, 1, 8),
            source: LinkSource.manual,
            customAttributes: {
              'goodlinks': {
                'source': 'goodlinks',
                'importedAt': '2026-12-14T00:00:00.000Z',
                'fields': {'summary': 'A synthetic summary.'},
                'highlights': [
                  {
                    'content': 'A synthetic highlight.',
                    'note': 'A Synthetic note.',
                    'createdAt': 1,
                  },
                ],
              },
            },
          ),
        ),
      );
      app.server.articles[url] = 'The article text is SYNTHETIC.';
      await showApp(tester, app);
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.text('A long read'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('details-reader')));
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets('GH73-AC13 Command-F, a search, and the next and previous '
        'match', (tester) async {
      final app = await searchable(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('reader-search'));
      expect(
        tester.binding.focusManager.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>(),
        isNotNull,
        reason: 'Command-F gives the focus to the search field',
      );
      await tester.enterText(field, 'SYNTHETIC');
      await tester.pumpAndSettle();
      expect(find.text('1 of 4'), findsOneWidget);
      expect(app.controller.readerMatches, hasLength(4));
      expect(find.byKey(const Key('reader-match-current')), findsOneWidget);
      expect(find.byKey(const Key('reader-match')), findsNWidgets(3));

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 of 4'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('4 of 4'), findsOneWidget, reason: 'it wraps');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 of 4'), findsOneWidget);
    });

    testWidgets('GH73-AC14 a search with no match says so', (tester) async {
      await searchable(tester);
      await tester.enterText(find.byKey(const Key('reader-search')), 'nowhere');
      await tester.pumpAndSettle();
      expect(find.text('No match'), findsOneWidget);
      expect(find.byKey(const Key('reader-match')), findsNothing);
      expect(find.byKey(const Key('reader-match-current')), findsNothing);
    });
  });

  group('GH-73 step 4a: the note and the tags', () {
    Future<void> writeNote(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.byKey(const Key('reader-note-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader-note-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reader-note-input')), text);
      await tester.tap(find.byKey(const Key('reader-note-save')));
      await tester.pumpAndSettle();
    }

    Future<Link> stored(TestApp app) async => (await app.service.find(url));

    testWidgets('GH73-AC15 a note goes into the atode namespace only', (
      tester,
    ) async {
      final app = await openReader(tester);
      expect(find.text('No note.'), findsOneWidget);
      await writeNote(tester, '  Read again before the review.  ');
      final link = await stored(app);
      final atode = link.customAttributes['atode']! as Map<String, Object?>;
      expect(atode['note'], 'Read again before the review.');
      expect(DateTime.tryParse(atode['noteChangedAt']! as String), isNotNull);
      expect(atode.keys, {'note', 'noteChangedAt'});
      expect(
        link.customAttributes['goodlinks'],
        readerLink().link.customAttributes['goodlinks'],
      );
      expect(find.text('Read again before the review.'), findsOneWidget);
      expect(find.text('No note.'), findsNothing);

      await writeNote(tester, '   ');
      // The removal keeps its time, so it can win a merge (GH82-AC1).
      final removed =
          (await stored(app)).customAttributes['atode']!
              as Map<String, Object?>;
      expect(removed.keys, {'noteChangedAt'});
      expect(find.text('No note.'), findsOneWidget);
    });

    testWidgets('GH73-AC16 a note over 4,000 characters changes nothing', (
      tester,
    ) async {
      final app = await openReader(tester);
      await writeNote(tester, 'x' * 4001);
      expect(find.text('A note has at most 4,000 characters.'), findsOneWidget);
      expect((await stored(app)).customAttributes['atode'], isNull);
    });

    testWidgets('GH73-AC16 a note over the 64 KiB limit of the link changes '
        'nothing', (tester) async {
      final app = await openReader(
        tester,
        link: readerLink(padding: 'p' * 63000),
      );
      await writeNote(tester, 'n' * 3000);
      expect(find.text('The note is too long for this link.'), findsOneWidget);
      expect((await stored(app)).customAttributes['atode'], isNull);
      expect(app.area.values['atode.sync.v1'], isNot(contains('attributes')));
    });

    testWidgets('GH73-AC21 the reader changes the tags of the link', (
      tester,
    ) async {
      final app = await openReader(
        tester,
        link: readerLink(tags: ['work', 'later']),
      );
      expect(find.byKey(const Key('reader-tag-work')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('reader-tag-input')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reader-tag-input')), 'rust');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader-tag-remove-later')));
      await tester.pumpAndSettle();
      expect((await stored(app)).tags, ['work', 'rust']);
      expect(find.byKey(const Key('reader-tag-rust')), findsOneWidget);
      expect(find.byKey(const Key('reader-tag-later')), findsNothing);

      await app.controller.syncNow();
      expect(app.server.states[url]!.link.tags, ['work', 'rust']);
    });

    testWidgets('GH73-AC18 GH73-AC20 notes wait for a newer server, and '
        'then sync', (tester) async {
      final app = await openReader(tester);
      app.server.attributesUnknown = true;
      await writeNote(tester, 'A synthetic note.');
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      expect(
        app.controller.syncStatus,
        'Synced. Notes wait for a newer server.',
      );
      expect(app.server.states[url]!.link.customAttributes['atode'], isNull);
      expect(app.controller.unsynced, {url});

      app.server.attributesUnknown = false;
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      expect(app.controller.syncStatus, 'Synced.');
      expect(app.controller.unsynced, isEmpty);
      expect(app.server.attributeCalls, [1]);
      final atode =
          app.server.states[url]!.link.customAttributes['atode']!
              as Map<String, Object?>;
      expect(atode['note'], 'A synthetic note.');
    });
  });

  group('GH-73 step 4b: highlights', () {
    const paragraph = 'The first synthetic paragraph of the article.';

    /// Drags the mouse over the whole [text] in the article.
    Future<void> select(WidgetTester tester, String text) async {
      final target = find.text(text);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final box = tester.getRect(target);
      // The text can wrap: from the first line to the end of the last.
      final start = box.topLeft + const Offset(1, 4);
      final end = box.bottomRight - const Offset(1, 4);
      final gesture = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      addTearDown(gesture.removePointer);
      await tester.pump();
      // A real mouse moves in small steps.
      for (var step = 1; step <= 20; step++) {
        await gesture.moveTo(Offset.lerp(start, end, step / 20)!);
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    Future<List<Object?>> stored(TestApp app) async {
      final link = await app.service.find(url);
      final atode = link.customAttributes['atode'];
      if (atode is! Map) return const [];
      return (atode['highlights'] as List?) ?? const [];
    }

    LinkState withHighlights() {
      final base = readerLink();
      return LinkState.created(
        base.link.copyWith(
          customAttributes: {
            ...base.link.customAttributes,
            'atode': {
              'highlights': [
                {
                  'id': 'h000000000000000a',
                  'content': 'A first synthetic mark.',
                  'createdAt': '2026-12-15T09:00:00.000Z',
                },
                {
                  'id': 'h000000000000000b',
                  'content': 'A second synthetic mark.',
                  'createdAt': '2026-12-15T09:10:00.000Z',
                },
              ],
            },
          },
        ),
      );
    }

    testWidgets('GH73-AC22 a highlight from the selected article text', (
      tester,
    ) async {
      final app = await openReader(tester);
      final button = find.byKey(const Key('reader-highlight'));
      expect(tester.widget<ShadIconButton>(button).enabled, isFalse);

      // With no selection, the key does nothing.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(await stored(app), isEmpty);

      await select(tester, paragraph);
      expect(tester.widget<ShadIconButton>(button).enabled, isTrue);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();

      final highlights = await stored(app);
      expect(highlights, hasLength(1));
      final made = highlights.single! as Map;
      expect(made['content'], paragraph);
      expect(made['id'], matches(RegExp(r'^h[0-9a-f]{16}$')));
      expect(DateTime.tryParse(made['createdAt'] as String), isNotNull);
      final shown = find.byKey(Key('reader-highlight-${made['id']}'));
      expect(shown, findsOneWidget);
      expect(
        find.descendant(of: shown, matching: find.text('From GoodLinks')),
        findsNothing,
      );
      // The GoodLinks highlight keeps its mark.
      expect(find.text('From GoodLinks'), findsOneWidget);
    });

    testWidgets('GH73-AC22 the Highlight button makes a highlight too', (
      tester,
    ) async {
      final app = await openReader(tester);
      await select(tester, paragraph);
      await tester.tap(find.byKey(const Key('reader-highlight')));
      await tester.pumpAndSettle();
      expect(
        [for (final h in await stored(app)) (h! as Map)['content']],
        [paragraph],
      );
    });

    testWidgets('GH73-AC23 a note on one highlight, and a delete of another', (
      tester,
    ) async {
      final app = await openReader(tester, link: withHighlights());
      final note = find.byKey(
        const Key('reader-highlight-note-h000000000000000a'),
      );
      await tester.ensureVisible(note);
      await tester.pumpAndSettle();
      await tester.tap(note);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reader-highlight-note-input')),
        ' Keep this one. ',
      );
      await tester.tap(find.byKey(const Key('reader-highlight-note-save')));
      await tester.pumpAndSettle();

      final delete = find.byKey(
        const Key('reader-highlight-delete-h000000000000000b'),
      );
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();

      final items = [for (final h in await stored(app)) h! as Map];
      expect(items, hasLength(2));
      expect(items.first['id'], 'h000000000000000a');
      expect(items.first['content'], 'A first synthetic mark.');
      expect(items.first['note'], 'Keep this one.');
      expect(DateTime.tryParse(items.first['updatedAt']! as String), isNotNull);
      // The delete leaves a tombstone (GH82-AC1).
      expect(items.last.keys, {'id', 'deletedAt'});
      expect(items.last['id'], 'h000000000000000b');
      expect(find.text('Keep this one.'), findsOneWidget);
      expect(find.text('A second synthetic mark.'), findsNothing);
      // The GoodLinks highlight has no controls.
      expect(find.text('From GoodLinks'), findsOneWidget);
      expect(find.textContaining('Note…'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('GH73-AC22 a highlight over 2,000 characters changes nothing', (
      tester,
    ) async {
      final app = await openReader(tester);
      await app.controller.addHighlight('x' * 2001);
      await tester.pumpAndSettle();
      expect(
        find.text('A highlight has 1 to 2,000 characters.'),
        findsOneWidget,
      );
      expect(await stored(app), isEmpty);
    });
  });

  testWidgets('GH82-AC9 the reader writes with times and shows no tombstone', (
    tester,
  ) async {
    final base = readerLink();
    final app = await openReader(
      tester,
      link: LinkState.created(
        base.link.copyWith(
          customAttributes: {
            ...base.link.customAttributes,
            'atode': {
              'highlights': [
                {
                  'id': 'h000000000000000a',
                  'content': 'A synthetic mark.',
                  'createdAt': '2026-12-15T09:00:00.000Z',
                },
                {
                  'id': 'h00000000000000dd',
                  'deletedAt': '2026-12-15T08:00:00.000Z',
                },
              ],
            },
          },
        ),
      ),
    );
    expect(find.text('A synthetic mark.'), findsOneWidget);
    final delete = find.byKey(
      const Key('reader-highlight-delete-h000000000000000a'),
    );
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await app.controller.saveNote('A synthetic note.');
    await tester.pumpAndSettle();

    final link = await app.service.find(url);
    final atode = link.customAttributes['atode']! as Map<String, Object?>;
    expect(atode['note'], 'A synthetic note.');
    expect(atode['noteChangedAt'], isA<String>());
    final items = [for (final h in atode['highlights']! as List) h! as Map];
    expect(
      [for (final h in items) h['id']],
      ['h000000000000000a', 'h00000000000000dd'],
    );
    expect(items.every((h) => h.containsKey('deletedAt')), isTrue);
    expect(find.text('A synthetic mark.'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  group('GH-73 step 3: the article text from the server', () {
    const noText =
        'Atode has no text of this article. Open the link to read it.';
    const paragraph = 'The first synthetic paragraph of the article.';

    testWidgets('GH73-AC25 the reader opens at once and then asks the '
        'server for the text', (tester) async {
      final app = TestApp();
      await app.signInBefore();
      app.server.put(readerLink());
      app.server.articles[url] = article;
      await showApp(tester, app);
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.text('A synthetic long read'));
      await tester.pumpAndSettle();

      app.server.articleGate = Completer<void>();
      await tester.tap(find.byKey(const Key('details-reader')));
      await tester.pump();
      expect(find.byKey(const Key('reader')), findsOneWidget);
      expect(find.text('A synthetic highlight.'), findsOneWidget);
      expect(find.text('Loading the article text…'), findsOneWidget);
      expect(find.text(paragraph), findsNothing);

      app.server.articleGate!.complete();
      app.server.articleGate = null;
      await tester.pumpAndSettle();
      expect(app.server.articleReads, [url]);
      expect(find.text(paragraph), findsOneWidget);
      expect(find.text('Loading the article text…'), findsNothing);
      expect(find.textContaining('1150 words'), findsOneWidget);
    });

    testWidgets('GH73-AC26 a link with no article says so and shows the '
        'rest', (tester) async {
      final app = await openReader(tester, withArticle: false);
      expect(app.server.articleReads, [url]);
      expect(find.text(noText), findsOneWidget);
      expect(find.text('A synthetic highlight.'), findsOneWidget);
      expect(find.byKey(const Key('reader-note-edit')), findsOneWidget);
    });

    testWidgets('GH73-AC27 an old server says that it has no text', (
      tester,
    ) async {
      final app = TestApp();
      await app.signInBefore();
      app.server.put(readerLink());
      // What server 0.14.0 answers for an endpoint that it does not know.
      app.server.articleFailures.add(
        ServerpodClientUnknownHttpException('Not found', 404),
      );
      await showApp(tester, app);
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.text('A synthetic long read'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('details-reader')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The server has no article text yet. Open the link to read it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('GH73-AC27 with no sign-in the reader asks to sign in and '
        'makes no call', (tester) async {
      // With no sign-in the app shows its sign-in view, so the test opens
      // the reader through the controller.
      final app = TestApp();
      await app.service.save(url, title: 'A synthetic long read');
      await app.controller.load();
      app.controller.select(app.controller.links.single);
      await app.controller.openReader();
      expect(app.controller.readerArticleStatus, ArticleReadStatus.notSignedIn);
      expect(app.server.articleReads, isEmpty);

      await tester.pumpWidget(
        ShadApp(
          home: ReaderView(
            controller: app.controller,
            onClose: () {},
            content: app.controller.reader!,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Sign in to read the article text in Atode.'),
        findsOneWidget,
      );
    });

    testWidgets('GH73-AC28 a failed call can try again', (tester) async {
      final app = TestApp();
      await app.signInBefore();
      app.server.put(readerLink());
      app.server.articles[url] = article;
      app.server.articleFailures.add(const SocketException('offline'));
      await showApp(tester, app);
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.text('A synthetic long read'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('details-reader')));
      await tester.pumpAndSettle();
      expect(find.text('The article text did not load.'), findsOneWidget);
      expect(find.text(paragraph), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('reader-article-retry')));
      await tester.tap(find.byKey(const Key('reader-article-retry')));
      await tester.pumpAndSettle();
      expect(find.text(paragraph), findsOneWidget);
      expect(find.byKey(const Key('reader-article-retry')), findsNothing);
      expect(app.server.articleReads, [url, url]);
    });

    testWidgets('GH73-AC29 a late answer for another link is dropped', (
      tester,
    ) async {
      const other = 'https://example.com/synthetic-other';
      final app = TestApp();
      await app.signInBefore();
      app.server.put(readerLink());
      app.server.put(
        LinkState.created(
          Link.capture(
            url: other,
            title: 'A synthetic other read',
            savedAt: DateTime.utc(2026, 12, 11),
            source: LinkSource.manual,
          ),
        ),
      );
      app.server.articles[url] = article;
      app.server.articles[other] = 'The text of the other link.';
      await showApp(tester, app);
      await app.controller.syncNow();
      await tester.pumpAndSettle();

      Link stored(String key) =>
          app.controller.links.singleWhere((l) => l.normalizedUrl == key);
      final gate = app.server.articleGate = Completer<void>();
      app.controller.select(stored(url));
      final first = app.controller.openReader();
      await tester.pump();
      app.server.articleGate = null;
      app.controller.select(stored(other));
      await app.controller.openReader();
      await tester.pumpAndSettle();
      expect(find.text('The text of the other link.'), findsOneWidget);

      gate.complete();
      await first;
      await tester.pumpAndSettle();
      expect(app.controller.reader!.link.normalizedUrl, other);
      expect(find.text('The text of the other link.'), findsOneWidget);
      expect(find.text(paragraph), findsNothing);
    });

    testWidgets('GH73-AC30 a second open uses the memory cache, and no '
        'text is asked again', (tester) async {
      final app = await openReader(tester);
      expect(app.server.articleReads, [url]);
      app.controller.closeReader();
      await tester.pumpAndSettle();
      await app.controller.openReader();
      await tester.pumpAndSettle();
      expect(find.text(paragraph), findsOneWidget);
      expect(app.server.articleReads, [url]);

      app.server.articles.remove(url);
      final none = await openReader(tester, withArticle: false);
      none.controller.closeReader();
      await none.controller.openReader();
      await tester.pumpAndSettle();
      expect(none.server.articleReads, [url, url]);
    });
  });
}
