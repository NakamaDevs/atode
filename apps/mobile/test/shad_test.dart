/// The mobile part of #60: the Atode theme, the bundled Inter, and the
/// behavior that the Material widgets gave before (GH60-AC12, AC13, AC15).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_mobile/src/ui/parts.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shad/shad.dart';

import 'support.dart';

/// Counts the HTTP clients that the code makes.
final class _CountingOverrides extends HttpOverrides {
  var clients = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    clients++;
    return super.createHttpClient(context);
  }
}

void main() {
  Future<MobileController> start(
    WidgetTester tester, {
    FakeStorageArea? files,
    FakeServer? server,
  }) async {
    final controller = controllerFor(files ?? memoryArea(), server: server);
    answerPendingShare(tester, null);
    await pumpApp(tester, AtodeMobileApp(controller: controller));
    return controller;
  }

  Future<void> share(WidgetTester tester, String path, String title) async {
    await sendShare(
      tester,
      SharedItem(text: '$title https://atode.example/$path'),
    );
    await settleSync(tester);
  }

  testWidgets('GH60-AC12 the app follows the system brightness', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await start(tester);
    final light = tester.element(find.text('No saved links yet.'));
    expect(ShadTheme.of(light).brightness, Brightness.light);
    expect(ShadTheme.of(light).colorScheme, atodeLightTheme.colorScheme);
    expect(ShadTheme.of(light).radius, atodeLightTheme.radius);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    await settleFonts(tester);
    final dark = tester.element(find.text('No saved links yet.'));
    expect(ShadTheme.of(dark).brightness, Brightness.dark);
    expect(ShadTheme.of(dark).colorScheme, atodeDarkTheme.colorScheme);
  });

  testWidgets('GH60-AC12 the root of the app is ShadApp with the Atode '
      'themes', (tester) async {
    await start(tester);
    final root = tester.widget<ShadApp>(find.byType(ShadApp));
    expect(root.theme, atodeLightTheme);
    expect(root.darkTheme, atodeDarkTheme);
    expect(root.themeMode ?? ShadThemeMode.system, ShadThemeMode.system);
  });

  test('GH60-AC12 no file of lib imports a Material or Cupertino library', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final banned = RegExp(
      r'''import\s+['"]package:(material_ui|cupertino_ui|flutter/material\.dart|flutter/cupertino\.dart|shad/material\.dart)''',
    );
    for (final file in files) {
      expect(
        banned.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });

  testWidgets('GH60-AC13 the screens load Inter from the theme package, and '
      'google_fonts reports no font that it could not load', (tester) async {
    final printed = <String>[];
    final before = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
    addTearDown(() => debugPrint = before);
    final overrides = _CountingOverrides();
    final beforeHttp = HttpOverrides.current;
    HttpOverrides.global = overrides;
    addTearDown(() => HttpOverrides.global = beforeHttp);

    /// Each text on the screen is in Inter, and the icons are in the
    /// Lucide font.
    void expectInter() {
      final texts = tester.widgetList<RichText>(find.byType(RichText));
      expect(texts, isNotEmpty);
      for (final text in texts) {
        expect(
          text.text.style?.fontFamily,
          anyOf(startsWith('Inter'), contains('Lucide')),
          reason: text.text.toPlainText(),
        );
      }
    }

    await start(tester);
    expectInter();
    await share(tester, 'one', 'Synthetic one');
    await settleFonts(tester);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('status')), findsOneWidget);
    expectInter();
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('server-url')), 'ftp://x');
    await tester.enterText(find.byKey(const ValueKey('token')), 'synthetic');
    await tester.tap(find.byKey(const ValueKey('save-sync')));
    await tester.pumpAndSettle();
    await settleFonts(tester);
    expect(find.byKey(const ValueKey('sync-message')), findsOneWidget);
    expectInter();
    debugPrint = before;

    expect(printed.where((line) => line.contains('google_fonts')), isEmpty);
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
    expect(overrides.clients, 0);
    final license = await tester.runAsync(
      () => rootBundle.loadString(interLicenseAsset),
    );
    expect(license, contains('SIL OPEN FONT LICENSE Version 1.1'));
  });

  testWidgets('GH60-AC15 the icon buttons keep their labels with a tap '
      'action, and Back goes back', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester);
    void expectButton(String key, String label) {
      expect(
        tester.getSemantics(find.byKey(ValueKey(key))),
        isSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          isEnabled: true,
        ),
        reason: key,
      );
      // The tooltip is still there, with the same text.
      final tooltip = tester.widget<ShadTooltip>(
        find.ancestor(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(ShadTooltip),
        ),
      );
      final shown = tooltip.builder(tester.element(find.byKey(ValueKey(key))));
      expect((shown as Text).data, label, reason: key);
    }

    expectButton('open-sync', 'Sync settings');
    // The E2E presses the button through its label.
    tester.semantics.tap(find.semantics.byLabel('Sync settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-url')), findsOneWidget);
    expectButton('sync-back', 'Back');
    tester.semantics.tap(find.semantics.byLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-url')), findsNothing);
    expect(find.byKey(const ValueKey('open-sync')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('GH60-AC15 the system back action closes the sync screen', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-url')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-url')), findsNothing);
  });

  testWidgets('GH60-AC15 a row is one node with the title, a line break, '
      'and the host', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester);
    await share(tester, 'row', 'Synthetic row');
    expect(
      tester.getSemantics(find.byKey(const ValueKey('link-row'))),
      isSemantics(label: 'Synthetic row\natode.example'),
    );
    handle.dispose();
  });

  testWidgets('GH60-AC15 a tap on the label of a field puts the cursor in '
      'that field', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    FocusNode focusOf(String key) =>
        tester.widget<ShadInput>(find.byKey(ValueKey(key))).focusNode!;
    expect(focusOf('server-url').hasFocus, isFalse);
    await tester.tap(find.text('Server URL'));
    await tester.pump();
    expect(focusOf('server-url').hasFocus, isTrue);
    await tester.tap(find.text('Token'));
    await tester.pump();
    expect(focusOf('token').hasFocus, isTrue);
    expect(focusOf('server-url').hasFocus, isFalse);
  });

  testWidgets('GH60-AC15 each field has its name as its label', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    for (final (key, label) in [
      ('server-url', 'Server URL'),
      ('token', 'Token'),
    ]) {
      // One node has the name: the visible text is not a second one.
      expect(find.semantics.byLabel(label), findsOne, reason: label);
      expect(
        find.descendant(
          of: find.bySemanticsLabel(label),
          matching: find.byKey(ValueKey(key)),
        ),
        findsOneWidget,
        reason: key,
      );
    }
    handle.dispose();
  });

  testWidgets('GH60-AC15 Save and Disconnect are off while a check runs', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final gate = Completer<ServerCheck>();
    final secrets = memoryArea();
    secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
      'serverUrl': 'http://localhost:8080/',
      'token': 'synthetic-token-0123456789-abcdefghijklmnop',
    });
    final controller = controllerFor(
      memoryArea(),
      secrets: secrets,
      check: (_) => gate.future,
    );
    answerPendingShare(tester, null);
    await pumpApp(tester, AtodeMobileApp(controller: controller));
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    bool on(String key) =>
        tester.widget<ShadButton>(find.byKey(ValueKey(key))).enabled;
    expect(on('save-sync'), isTrue);
    expect(on('disconnect'), isTrue);
    await tester.enterText(
      find.byKey(const ValueKey('server-url')),
      'http://localhost:8080',
    );
    await tester.enterText(
      find.byKey(const ValueKey('token')),
      'synthetic-token-0123456789-abcdefghijklmnop',
    );
    await tester.tap(find.byKey(const ValueKey('save-sync')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(on('save-sync'), isFalse);
    expect(on('disconnect'), isFalse);
    gate.complete(ServerCheck.connected);
    await tester.pumpAndSettle();
    expect(on('save-sync'), isTrue);
    expect(on('disconnect'), isTrue);
    handle.dispose();
  });

  testWidgets('GH60-AC15 on iOS, a swipe from the left edge goes back', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    // A short swipe, and a swipe that starts off the edge, do nothing.
    await tester.dragFrom(const Offset(5, 300), const Offset(30, 0));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(120, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-url')), findsOneWidget);
    await tester.dragFrom(const Offset(5, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-url')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('GH60-AC15 the fields keep their keyboard settings', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    final url = tester.widget<ShadInput>(
      find.byKey(const ValueKey('server-url')),
    );
    expect(url.keyboardType, TextInputType.url);
    expect(url.autocorrect, isFalse);
    expect(url.obscureText, isFalse);
    final token = tester.widget<ShadInput>(find.byKey(const ValueKey('token')));
    expect(token.obscureText, isTrue);
    expect(token.autocorrect, isFalse);
    expect(token.enableSuggestions, isFalse);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('GH60-AC15 a pull down starts a sync, and a short pull does '
        'not, on ${platform.name}', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final files = memoryArea();
      final secrets = memoryArea();
      secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
        'serverUrl': 'http://localhost:8080/',
        'token': 'synthetic-token-0123456789-abcdefghijklmnop',
      });
      final server = FakeServer();
      final controller = controllerFor(files, secrets: secrets, server: server);
      answerPendingShare(tester, null);
      await pumpApp(tester, AtodeMobileApp(controller: controller));
      expect(find.textContaining('Synced at'), findsOneWidget);

      Link remote(String path, String title) => Link.capture(
        url: 'https://atode-e2e.example/$path',
        title: title,
        savedAt: DateTime.utc(2026, 12, 14, 8),
        source: LinkSource.manual,
      );

      server.put(LinkState.created(remote('short', 'Synthetic short pull')));
      await tester.drag(
        find.byKey(const ValueKey('links')),
        const Offset(0, PullToSync.distance - 20),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic short pull'), findsNothing);
      final pulls = server.pulls;

      // The empty list and the list with rows both take the pull.
      await tester.drag(
        find.byKey(const ValueKey('links')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic short pull'), findsOneWidget);
      expect(find.byKey(const ValueKey('syncing')), findsNothing);
      // One pull is one sync, also while the list springs back.
      expect(server.pulls, pulls + 1);

      server.put(LinkState.created(remote('rows', 'Synthetic second pull')));
      await tester.drag(
        find.byKey(const ValueKey('links')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic second pull'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
