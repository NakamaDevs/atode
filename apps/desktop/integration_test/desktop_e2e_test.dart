/// GH30-AC15: the app against a real local Atode server. It runs only from
/// `mise run desktop:e2e` (scripts/desktop-e2e.sh and
/// e2e/scenarios/gh30_desktop_test.dart), which starts the server and
/// gives these values with --dart-define:
///
/// - `ATODE_E2E_SERVER`: the URL of the local server.
/// - `ATODE_E2E_TOKEN_FILE`: a 0600 file that holds a synthetic token of a
///   throwaway database. The token is never a process argument.
/// - `ATODE_E2E_HOME`, `ATODE_E2E_PROFILE`, `ATODE_E2E_MCP_PROFILE`: the
///   data folder and profile names of this run.
/// - `ATODE_E2E_BASE`: the start of each synthetic URL.
/// - `ATODE_E2E_SHOTS`: the folder for the screenshots.
/// - `ATODE_E2E_BINARY`: a copy of the `atode` binary of the release build,
///   because this debug build has none.
///
/// On macOS the app keeps its sign-in in the login Keychain under the run's
/// profile name, and signs out at the end, which deletes it.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:atode_desktop/src/desktop_controller.dart';
import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

const server = String.fromEnvironment('ATODE_E2E_SERVER');
const tokenFile = String.fromEnvironment('ATODE_E2E_TOKEN_FILE');
const home = String.fromEnvironment('ATODE_E2E_HOME');
const profile = String.fromEnvironment('ATODE_E2E_PROFILE');
const mcpProfile = String.fromEnvironment('ATODE_E2E_MCP_PROFILE');
const base = String.fromEnvironment('ATODE_E2E_BASE');
const shots = String.fromEnvironment('ATODE_E2E_SHOTS');
const binary = String.fromEnvironment('ATODE_E2E_BINARY');

final _frame = GlobalKey();
DesktopController? _controller;

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final boundary =
        _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(p.join(shots, '$name.png'));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
    print('screenshot: ${file.path}');
  });
}

/// Waits in real time until [done], as a sync talks to a real server.
Future<void> until(
  WidgetTester tester,
  bool Function() done, {
  Duration limit = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(limit);
  while (!done()) {
    if (DateTime.now().isAfter(end)) {
      final state = _controller;
      fail(
        'timed out; query "${state?.query}", filter ${state?.filter.name}, '
        'links ${state?.links.map((l) => l.url).toList()}, '
        'unsynced ${state?.unsynced.length}, message ${state?.message}',
      );
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late DesktopController controller;

  testWidgets('GH30-AC15 sign in with a token, save, read, archive, and '
      'sync with the local server', (tester) async {
    expect(server, isNotEmpty, reason: 'run it with mise run desktop:e2e');
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    final token = (await tester.runAsync(() => File(tokenFile).readAsString()))!
        .trim();

    controller = (await tester.runAsync(
      () => openDesktop(
        environment: {
          ...Platform.environment,
          'ATODE_HOME': home,
          appProfileVariable: profile,
          mcpProfileVariable: mcpProfile,
        },
        executable: Platform.resolvedExecutable,
        operatingSystem: Platform.operatingSystem,
        binary: binary,
      ),
    ))!;
    _controller = controller;
    useBundledFonts();
    await tester.pumpWidget(
      RepaintBoundary(
        key: _frame,
        child: AtodeDesktopApp(controller: controller, openUrl: (_) {}),
      ),
    );
    // Sign out also after a failure, so no entry of this run stays in the
    // Keychain.
    addTearDown(() async {
      if (controller.signedIn == true) {
        await tester.runAsync(controller.signOut);
      }
    });
    await tester.runAsync(controller.load);
    await tester.pumpAndSettle();
    expect(find.text('Use a token instead'), findsOneWidget);
    await shot(tester, 'desktop-sign-in');

    await tester.enterText(find.byKey(const Key('server')), server);
    await tester.tap(find.text('Use a token instead'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('token')), token);
    await tester.tap(find.text('Sign in with the token'));
    await until(tester, () => controller.signedIn == true && !controller.busy);
    await tester.pumpAndSettle();
    expect(controller.message, isNull);
    print('signed in on ${controller.serverUrl} as profile $profile');

    for (final (path, title) in [
      ('dart-desktop', 'Synthetic: Dart on the desktop'),
      ('flutter-linux', 'Synthetic: Flutter on Linux'),
      ('offline-first', 'Synthetic: Offline first'),
    ]) {
      await tester.tap(find.byKey(const Key('save-link')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('url')), '$base/$path');
      await tester.tap(find.text('Save'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      // The title comes from the server's copy for a link of another
      // client. Here the save has no page title, so it shows the URL.
      expect(find.text('$base/$path'), findsWidgets);
      print('saved $base/$path ($title)');
    }
    expect(find.text('Not synced'), findsWidgets);
    await shot(tester, 'desktop-not-synced');

    await tester.runAsync(controller.syncNow);
    await until(
      tester,
      () => controller.unsynced.isEmpty && !controller.syncing,
    );
    await tester.pumpAndSettle();
    print(
      'sync: unsynced ${controller.unsynced.length}, '
      'status ${controller.syncStatus}',
    );
    expect(controller.syncStatus, 'Synced.');
    expect(find.text('Not synced'), findsNothing);
    print('sync: ${controller.syncStatus}');

    Future<void> search(String words, int count) async {
      // The details pane can hold the focus, so focus the field first.
      await tester.tap(find.byKey(const Key('search')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search')), words);
      await until(
        tester,
        () => controller.query == words && controller.links.length == count,
      );
      await tester.pumpAndSettle();
    }

    await search('dart-desktop', 1);
    expect(find.byKey(const ValueKey('link-tile')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('link-tile')));
    await tester.pumpAndSettle();
    await shot(tester, 'desktop-search-details');
    await tester.tap(find.byKey(const Key('details-read')));
    await until(tester, () => controller.links.isEmpty);

    await search('offline-first', 1);
    await tester.tap(find.byKey(const Key('archive')));
    await until(tester, () => controller.links.isEmpty);
    await search('', 1);
    await tester.runAsync(controller.syncNow);
    await until(
      tester,
      () => controller.unsynced.isEmpty && !controller.syncing,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-tile')), findsOneWidget);
    expect(find.text('Not synced'), findsNothing);
    await shot(tester, 'desktop-unread');
    print('marked $base/dart-desktop read, archived $base/offline-first');

    await tester.tap(find.byKey(const Key('open-settings')));
    await until(tester, () => controller.mcpStatus != null);
    await tester.pumpAndSettle();
    expect(find.textContaining('mcp serve'), findsWidgets);
    expect(find.text('The MCP server is not signed in.'), findsOneWidget);
    await shot(tester, 'desktop-settings');
    await tester.tap(find.byKey(const Key('mcp-switch')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(controller.mcpEnabled, isFalse);
    print('MCP switch: off');

    await tester.tap(find.text('Sign out'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(controller.signedIn, isFalse);
    final left = await tester.runAsync(
      () => controller.service.vault.read(profile),
    );
    expect(left, isNull, reason: 'sign out deletes the Keychain entry');
    print('signed out; the vault entry of $profile is deleted');
  });
}
