import 'dart:convert';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  String? clipboardText;
  final opened = <String>[];

  setUp(() {
    clipboardText = null;
    opened.clear();
  });

  Future<void> show(WidgetTester tester, TestApp app) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return clipboardText == null ? null : {'text': clipboardText};
        }
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      AtodeDesktopApp(controller: app.controller, openUrl: opened.add),
    );
    await app.controller.load();
    await tester.pumpAndSettle();
  }

  Future<void> saveLocally(TestApp app, String url, {bool read = false}) async {
    await app.service.save(url, title: 'Title of $url');
    if (read) await app.service.markRead(url);
  }

  testWidgets('GH30-AC4 a fresh install shows sign-in, and sign-in shows the '
      'list', (tester) async {
    final signIn = FakeSignIn();
    final app = TestApp(signIn: signIn);
    await show(tester, app);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Use a token instead'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(signIn.servers, [serverUrl]);
    expect(find.byKey(const Key('search')), findsOneWidget);
    expect(find.text('No unread links.'), findsOneWidget);
  });

  testWidgets('GH30-AC4 "Use a token instead" signs in with the pasted '
      'token', (tester) async {
    final app = TestApp();
    await show(tester, app);
    await tester.tap(find.text('Use a token instead'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('token')), ' $fakeToken ');
    await tester.tap(find.text('Sign in with the token'));
    await tester.pumpAndSettle();
    expect(app.tokenSignIns, [fakeToken]);
    expect(find.byKey(const Key('search')), findsOneWidget);
  });

  testWidgets('GH30-AC4 a failed sign-in shows its message and stays on the '
      'sign-in screen', (tester) async {
    final app = TestApp(
      signIn: FakeSignIn(
        failure: const SignInException('The person selected "Deny".'),
      ),
    );
    await show(tester, app);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('The person selected "Deny".'), findsOneWidget);
    expect(find.byKey(const Key('search')), findsNothing);
  });

  testWidgets('GH30-AC5 the token is in the vault, and in no stored value or '
      'screen', (tester) async {
    final app = TestApp();
    await show(tester, app);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await saveLocally(app, 'https://example.com/a');
    await app.controller.syncNow();
    await tester.pumpAndSettle();
    expect(app.vault.tokens['desktop'], contains(fakeToken));
    expect(jsonEncode(app.area.values), isNot(contains(fakeToken)));
    expect(jsonEncode(app.mcp.area.values), isNot(contains(fakeToken)));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining(fakeToken), findsNothing);
    expect(find.textContaining('atode_test_'), findsNothing);
  });

  testWidgets('GH30-AC6 with no Secret Service, sign-in names it and keeps no '
      'token', (tester) async {
    final app = TestApp(vault: TestVault(missing: true));
    await show(tester, app);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no Secret Service answered'), findsOneWidget);
    expect(app.vault.tokens, isEmpty);
    expect(find.byKey(const Key('search')), findsNothing);
  });

  testWidgets('GH30-AC8 with no network, a saved URL shows at once as not '
      'synced, and syncs when the network returns', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    app.server.offline = true;
    await show(tester, app);
    await tester.tap(find.byTooltip('Save a link'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('url')),
      'https://example.com/offline',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('https://example.com/offline'), findsWidgets);
    expect(find.text('Not synced'), findsWidgets);
    await app.timers.elapse(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Not synced'), findsWidgets);
    expect(find.textContaining('could not reach'), findsWidgets);
    app.server.offline = false;
    await app.timers.elapse(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(find.text('Not synced'), findsNothing);
    expect(app.server.states.keys, ['https://example.com/offline']);
  });

  testWidgets('GH30-AC9 the save screen takes the URL from the clipboard', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    clipboardText = 'see https://example.com/from-clipboard now';
    await tester.tap(find.byTooltip('Save a link'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('url')));
    expect(field.controller!.text, 'https://example.com/from-clipboard');
  });

  testWidgets('GH30-AC9 clipboard text with no URL leaves the field empty', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    clipboardText = 'no link here';
    await tester.tap(find.byTooltip('Save a link'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('url')));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('GH30-AC8 a URL that is not http or https shows an error', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byTooltip('Save a link'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('url')), 'ftp://example.com/');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('http'), findsWidgets);
    expect(await app.service.list(includeArchived: true), isEmpty);
  });

  testWidgets('GH30-AC10 search shows the matches of every word', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/dart-guide');
    await saveLocally(app, 'https://example.com/flutter-desktop');
    await saveLocally(app, 'https://other.example/dart-desktop');
    await show(tester, app);
    expect(find.byKey(const ValueKey('link-tile')), findsNWidgets(3));
    await tester.enterText(find.byKey(const Key('search')), 'DART desktop');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-tile')), findsOneWidget);
    expect(
      find.text('Title of https://other.example/dart-desktop'),
      findsWidgets,
    );
  });

  testWidgets('GH30-AC10 read, unread, and archive work from the list and the '
      'details, and each change syncs', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/one');
    await show(tester, app);
    await app.timers.elapse(const Duration(seconds: 1));
    final before = app.server.calls;

    await tester.tap(find.byTooltip('Mark as read'));
    await tester.pumpAndSettle();
    expect(find.text('No unread links.'), findsOneWidget);
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-tile')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('link-tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('details-unread')));
    await tester.pumpAndSettle();
    expect(find.text('No read links.'), findsOneWidget);

    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-tile')), findsOneWidget);

    await app.timers.elapse(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(app.server.calls, greaterThan(before));
    final state = app.server.states['https://example.com/one']!;
    expect(state.link.isArchived, isTrue);
    expect(state.link.isRead, isFalse);
  });

  testWidgets('GH30-AC10 the details open the link in the browser', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/open-me');
    await show(tester, app);
    await tester.tap(find.byKey(const ValueKey('link-tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(opened, ['https://example.com/open-me']);
  });

  testWidgets('GH30-AC13 settings show the MCP switch, the set-up line, and '
      'the sign-in of the mcp profile', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const Key('mcp-switch'));
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(find.text(app.mcp.setupLine), findsOneWidget);

    await tester.tap(find.byTooltip('Copy the set-up line'));
    await tester.pumpAndSettle();
    expect(clipboardText, app.mcp.setupLine);

    expect(find.text('The MCP server is not signed in.'), findsOneWidget);
    await tester.tap(find.text('Sign in the MCP server'));
    await tester.pumpAndSettle();
    expect(app.mcp.signIns, 1);
    expect(find.textContaining('The MCP server is signed in'), findsOneWidget);
  });

  testWidgets('GH30-AC14 the switch writes mcp_enabled: false to the mcp '
      'profile', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mcp-switch')));
    await tester.pumpAndSettle();
    final settings = app.mcp.area.values[ProfileSettings.key]! as Map;
    expect(settings[ProfileSettings.mcpEnabledField], isFalse);
    expect(
      tester.widget<SwitchListTile>(find.byKey(const Key('mcp-switch'))).value,
      isFalse,
    );
  });

  testWidgets('GH30-AC4 sign out goes back to the sign-in screen and keeps '
      'the links', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/kept');
    await show(tester, app);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Use a token instead'), findsOneWidget);
    expect(app.vault.tokens, isEmpty);
    expect(await app.service.list(), hasLength(1));
  });

  testWidgets('GH30-AC11 a vault error in a sync shows on the status line, '
      'and a later good sync replaces it', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    app.vault.locked = true;
    await tester.tap(find.byTooltip('Sync now'));
    await tester.pumpAndSettle();
    expect(find.text('The macOS Keychain is locked.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    app.vault.locked = false;
    await tester.tap(find.byTooltip('Sync now'));
    await tester.pumpAndSettle();
    expect(find.text('The macOS Keychain is locked.'), findsNothing);
    expect(find.text('Synced.'), findsOneWidget);
  });

  testWidgets('GH30-AC11 a timer sync that fails on the vault shows it', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    app.vault.locked = true;
    await app.timers.elapse(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(find.text('The macOS Keychain is locked.'), findsOneWidget);
  });
}
