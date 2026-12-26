/// Shows the full app in a widget test, with synthetic links.
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'support.dart';

/// Waits until google_fonts has loaded Inter from the assets. It loads in
/// real time, and no load may end after the test.
Future<void> settleFonts(WidgetTester tester) async {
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
}

LinkState savedLink(
  String path, {
  int minutes = 0,
  List<String> tags = const [],
  String host = 'example.com',
}) => LinkState.created(
  Link.capture(
    url: 'https://$host/$path',
    title: 'Title $path',
    // Before the clock of TestApp.
    savedAt: DateTime.utc(2026, 12, 1, 10).add(Duration(minutes: minutes)),
    source: LinkSource.chromeExtension,
  ).copyWith(tags: tags),
);

/// Shows the signed-in app after its first sync with [links] on the server.
Future<TestApp> showApp(
  WidgetTester tester, {
  List<LinkState> links = const [],
  Size size = const Size(1200, 800),
  TestApp? app,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  // The save dialog reads the clipboard. It is empty here.
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => null,
  );
  final shown = app ?? TestApp();
  await shown.signInBefore();
  links.forEach(shown.server.put);
  useBundledFonts();
  await tester.pumpWidget(
    AtodeDesktopApp(
      key: ValueKey(shown),
      controller: shown.controller,
      openUrl: (_) {},
    ),
  );
  await shown.controller.load();
  await shown.controller.syncNow();
  await tester.pumpAndSettle();
  await settleFonts(tester);
  return shown;
}

Future<void> resize(WidgetTester tester, double width, [double? height]) async {
  tester.view.physicalSize = Size(
    width,
    height ?? tester.view.physicalSize.height,
  );
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}
