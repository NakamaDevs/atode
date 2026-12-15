import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/reader.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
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
}
