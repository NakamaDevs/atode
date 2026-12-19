/// GH-77: the desktop app with a library of 150,000 links. It runs only
/// from `mise run desktop:scale` (e2e/scenarios/gh77_desktop_scale_test.dart),
/// which starts a local server with the links and gives these values with
/// --dart-define:
///
/// - `ATODE_SCALE_SERVER`: the URL of the local server.
/// - `ATODE_SCALE_TOKEN_FILE`: a 0600 file with the synthetic token of the
///   throwaway database. The token is never a process argument.
/// - `ATODE_SCALE_HOME`, `ATODE_SCALE_PROFILE`, `ATODE_SCALE_MCP_PROFILE`:
///   the data folder and the profile names of this run.
/// - `ATODE_SCALE_LINKS`: how many links the server has.
/// - `ATODE_SCALE_PREFIX`: the start of the URL of each of them.
///
/// It prints one `scale:` line for each step. The build is a debug build,
/// so a release build is not slower.
library;

import 'dart:io';

import 'package:atode_desktop/src/desktop_controller.dart';
import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const server = String.fromEnvironment('ATODE_SCALE_SERVER');
const tokenFile = String.fromEnvironment('ATODE_SCALE_TOKEN_FILE');
const home = String.fromEnvironment('ATODE_SCALE_HOME');
const profile = String.fromEnvironment('ATODE_SCALE_PROFILE');
const mcpProfile = String.fromEnvironment('ATODE_SCALE_MCP_PROFILE');
const links = int.fromEnvironment('ATODE_SCALE_LINKS');
const prefix = String.fromEnvironment('ATODE_SCALE_PREFIX');

String megabytes(int bytes) => '${(bytes / 1048576).toStringAsFixed(0)} MiB';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<DesktopController> open(WidgetTester tester) async =>
      (await tester.runAsync(
        () => openDesktop(
          environment: {
            ...Platform.environment,
            'ATODE_HOME': home,
            appProfileVariable: profile,
            mcpProfileVariable: mcpProfile,
          },
          executable: Platform.resolvedExecutable,
          operatingSystem: Platform.operatingSystem,
          // The MCP server is not part of this run.
          binary: '/usr/bin/false',
        ),
      ))!;

  /// Waits in real time until [done].
  Future<void> until(
    WidgetTester tester,
    bool Function() done, {
    required Duration limit,
    required String what,
  }) async {
    final end = DateTime.now().add(limit);
    while (!done()) {
      if (DateTime.now().isAfter(end)) fail('timed out: $what');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
  }

  /// Runs [step] and the frames after it, and prints how long both took.
  Future<void> timed(
    WidgetTester tester,
    String label,
    Future<void> Function() step,
  ) async {
    final watch = Stopwatch()..start();
    await tester.runAsync(step);
    await tester.pumpAndSettle();
    watch.stop();
    print('scale: $label: ${watch.elapsedMilliseconds} ms');
  }

  testWidgets('GH-77 the app with a library of 150,000 links', (tester) async {
    expect(server, isNotEmpty, reason: 'run it with mise run desktop:scale');
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    final token = (await tester.runAsync(() => File(tokenFile).readAsString()))!
        .trim();

    var controller = await open(tester);
    useBundledFonts();
    await tester.pumpWidget(
      AtodeDesktopApp(controller: controller, openUrl: (_) {}),
    );
    addTearDown(() async {
      if (controller.signedIn == true) {
        await tester.runAsync(controller.signOut);
      }
    });
    await tester.runAsync(controller.load);
    await tester.pumpAndSettle();

    // 1. Sign in. The first sync pulls every link, in pages of 500.
    await tester.enterText(find.byKey(const Key('server')), server);
    await tester.tap(find.text('Use a token instead'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('token')), token);
    final sync = Stopwatch()..start();
    await tester.tap(find.text('Sign in with the token'));
    await until(
      tester,
      () =>
          controller.signedIn == true &&
          !controller.busy &&
          controller.window.length >= links,
      limit: const Duration(minutes: 30),
      what:
          'the first sync; ${controller.window.length} links, '
          'message ${controller.message}',
    );
    await tester.pumpAndSettle();
    sync.stop();
    expect(controller.message, isNull);
    print(
      'scale: sign-in and first sync of ${controller.window.length} links: '
      '${(sync.elapsedMilliseconds / 1000).toStringAsFixed(1)} s',
    );
    print(
      'scale: memory after the first sync: '
      '${megabytes(ProcessInfo.currentRss)}',
    );

    // 2. What the person does, with the library in the app.
    await tester.tap(find.byKey(const Key('save-link')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('url')), '${prefix}new-one');
    final save = Stopwatch()..start();
    await tester.tap(find.text('Save'));
    await until(
      tester,
      () => controller.links.any((link) => link.url == '${prefix}new-one'),
      limit: const Duration(minutes: 2),
      what: 'the save',
    );
    await tester.pumpAndSettle();
    save.stop();
    print(
      'scale: save of one link, until the list shows it: '
      '${save.elapsedMilliseconds} ms',
    );

    final target = controller.links.firstWhere(
      (link) => link.url == '$prefix${links ~/ 2}',
    );
    await timed(
      tester,
      'mark one link read, until the list shows it',
      () => controller.setRead(target, true),
    );
    expect(
      controller.links.any(
        (link) => link.normalizedUrl == target.normalizedUrl,
      ),
      isFalse,
      reason: 'The filter shows unread links.',
    );
    await timed(
      tester,
      'search with one match',
      () => controller.setQuery('gh77/${links ~/ 3} '.trim()),
    );
    expect(controller.links, isNotEmpty);
    await timed(
      tester,
      'search with no match',
      () => controller.setQuery('no-such-word-zzzz'),
    );
    expect(controller.links, isEmpty);
    await timed(tester, 'clear the search', () => controller.setQuery(''));
    await timed(
      tester,
      'show the read links',
      () => controller.setFilter(LinkFilter.read),
    );
    expect(controller.links, hasLength(1));
    await timed(
      tester,
      'show the unread links',
      () => controller.setFilter(LinkFilter.unread),
    );
    await timed(
      tester,
      'archive one link',
      () => controller.archive(controller.links.first),
    );
    // The changes go to the server.
    await until(
      tester,
      () => !controller.busy && controller.unsynced.isEmpty,
      limit: const Duration(minutes: 5),
      what: 'the sync of the changes; unsynced ${controller.unsynced.length}',
    );
    print(
      'scale: memory after these steps: '
      '${megabytes(ProcessInfo.currentRss)}',
    );

    // 3. The app starts again on the stored library.
    final again = await open(tester);
    final start = Stopwatch()..start();
    await tester.pumpWidget(
      AtodeDesktopApp(controller: again, openUrl: (_) {}),
    );
    await tester.runAsync(again.load);
    await tester.pumpAndSettle();
    start.stop();
    print(
      'scale: start of the app with ${again.window.length} unread links, '
      'until the list shows: ${start.elapsedMilliseconds} ms',
    );
    expect(again.window.length, greaterThanOrEqualTo(links - 2));
    controller = again;
  });
}
