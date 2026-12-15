import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/reader.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'support.dart';

const url = 'https://example.com/synthetic-reader';

/// A synthetic link with GoodLinks data in the GH-41 shape.
LinkState readerLink() => LinkState.created(
  Link(
    url: url,
    normalizedUrl: url,
    title: 'A synthetic long read',
    savedAt: DateTime.utc(2026, 12, 1, 8),
    source: LinkSource.manual,
    customAttributes: {
      'goodlinks': {
        'source': 'goodlinks',
        'importedAt': '2026-12-14T00:00:00.000Z',
        'fields': {
          'summary': 'A synthetic summary of the long read.',
          'author': 'Synthetic Author',
          'wordCount': 1150,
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
}) async {
  final app = TestApp();
  await app.signInBefore();
  app.server.put(readerLink());
  if (withArticle) app.articles.texts[url] = article;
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
      find.text(
        'The article text is not stored yet. Open the link to read it.',
      ),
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
      app.articles.texts[url] = 'The article text is SYNTHETIC.';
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
}
