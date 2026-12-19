import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show accountDeletionPage;
import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/backup.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shad/shad.dart';

import 'support.dart';

/// Counts each HTTP client that code under test makes through dart:io.
final class _CountingOverrides extends HttpOverrides {
  var clients = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    clients++;
    return super.createHttpClient(context);
  }
}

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
    useBundledFonts();
    await tester.pumpWidget(
      AtodeDesktopApp(controller: app.controller, openUrl: opened.add),
    );
    await app.controller.load();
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
    }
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
    await tester.tap(find.byKey(const Key('open-settings')));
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
    await tester.tap(find.byKey(const Key('save-link')));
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
    await tester.tap(find.byKey(const Key('save-link')));
    await tester.pumpAndSettle();
    final field = tester.widget<ShadInput>(find.byKey(const Key('url')));
    expect(field.controller!.text, 'https://example.com/from-clipboard');
  });

  testWidgets('GH30-AC9 clipboard text with no URL leaves the field empty', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    clipboardText = 'no link here';
    await tester.tap(find.byKey(const Key('save-link')));
    await tester.pumpAndSettle();
    final field = tester.widget<ShadInput>(find.byKey(const Key('url')));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('GH30-AC8 a URL that is not http or https shows an error', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('save-link')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('url')), 'ftp://example.com/');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SaveDialog),
        matching: find.textContaining('http'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('url')), findsOneWidget);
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

    await tester.tap(find.byKey(const Key('mark-read')));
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
    await tester.tap(find.byKey(const Key('archive')));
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

  Future<void> archived(TestApp app, List<String> urls) async {
    for (final url in urls) {
      await saveLocally(app, url);
      await app.service.archive(url);
    }
  }

  testWidgets('GH69-AC9 delete one archived link after the confirmation', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await archived(app, ['https://example.com/a', 'https://example.com/b']);
    await saveLocally(app, 'https://example.com/live');
    await show(tester, app);
    // A live link has no delete and no check box.
    expect(find.byKey(const Key('delete')), findsNothing);
    expect(find.byKey(const Key('check')), findsNothing);

    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete')), findsNWidgets(2));
    expect(find.byKey(const Key('check')), findsNWidgets(2));
    expect(find.byKey(const Key('select-all')), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete')).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 archived link?'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cancel-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-tile')), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('delete')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-tile')), findsOneWidget);

    await app.timers.elapse(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final deleted = [
      for (final url in ['https://example.com/a', 'https://example.com/b'])
        if (app.server.states[url]?.isDeleted ?? false) url,
    ];
    expect(deleted, hasLength(1));
    expect(app.server.states['https://example.com/live']!.isDeleted, isFalse);
  });

  testWidgets('GH69-AC9 select all and delete the archived links', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    final urls = [for (var i = 0; i < 3; i++) 'https://example.com/$i'];
    await archived(app, urls);
    await show(tester, app);
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (0)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('check')).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('select-all')));
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (3)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-selected')));
    await tester.pumpAndSettle();
    expect(find.text('Delete 3 archived links?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.text('No archived links.'), findsOneWidget);

    await app.timers.elapse(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    for (final url in urls) {
      expect(app.server.states[url]!.isDeleted, isTrue, reason: url);
    }
  });

  testWidgets('GH69-AC9 a search hides checked links from the delete', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    final urls = [
      'https://example.com/alpha',
      'https://example.com/beta',
      'https://example.com/gamma',
    ];
    await archived(app, urls);
    await show(tester, app);
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('select-all')));
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (3)'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('search')), 'beta');
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete-selected')));
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 archived link?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();

    await app.timers.elapse(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(app.server.states[urls[1]]!.isDeleted, isTrue);
    expect(app.server.states[urls[0]]!.isDeleted, isFalse);
    expect(app.server.states[urls[2]]!.isDeleted, isFalse);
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

  testWidgets('Delete account opens the deletion page of the server in the '
      'browser', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.textContaining('deletes the account'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('delete-account')));
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    expect(opened, ['${accountDeletionPage(app.controller.serverUrl)}']);
    // The app deletes nothing itself: the server page asks to confirm.
    expect(app.controller.signedIn, isTrue);
  });

  testWidgets('GH30-AC13 settings show the MCP switch, the set-up line, and '
      'the sign-in of the mcp profile', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const Key('mcp-switch'));
    expect(tester.widget<ShadSwitch>(toggle).value, isTrue);
    expect(find.text(app.mcp.setupLine), findsOneWidget);

    await tester.tap(find.byKey(const Key('copy-setup-line')));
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
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mcp-switch')));
    await tester.pumpAndSettle();
    final settings = app.mcp.area.values[ProfileSettings.key]! as Map;
    expect(settings[ProfileSettings.mcpEnabledField], isFalse);
    expect(
      tester.widget<ShadSwitch>(find.byKey(const Key('mcp-switch'))).value,
      isFalse,
    );
  });

  testWidgets('GH71-AC9 settings show the backup: switch, interval, place, '
      'and the last result', (tester) async {
    final app = TestApp(
      backup: true,
      backupPlace: Directory('/Users/test/iCloud/Atode Backups'),
    );
    app.area.values[DesktopBackup.storageKey] = {
      'enabled': false,
      'interval': 'day',
      'lastAt': '2026-12-14T20:00:00.000Z',
      'lastGoodAt': '2026-12-14T20:00:00.000Z',
      'lastName': 'atode-backup-20261214T200000Z-desktop-macos',
      'lastError': null,
    };
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();

    expect(find.text('Backup'), findsOneWidget);
    expect(find.text('/Users/test/iCloud/Atode Backups'), findsOneWidget);
    final last = DateTime.utc(
      2026,
      12,
      14,
      20,
    ).toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ');
    expect(find.text('Last backup: $last, good.'), findsOneWidget);
    expect(find.byKey(const Key('backup-now')), findsOneWidget);

    final toggle = find.byKey(const Key('backup-switch'));
    expect(tester.widget<ShadSwitch>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<ShadSwitch>(toggle).value, isTrue);
    expect(
      (app.area.values[DesktopBackup.storageKey]! as Map)['enabled'],
      isTrue,
    );

    await tester.ensureVisible(find.text('Every week'));
    await tester.tap(find.text('Every week'));
    await tester.pumpAndSettle();
    expect(
      (app.area.values[DesktopBackup.storageKey]! as Map)['interval'],
      'week',
    );
  });

  testWidgets('GH71-AC16 GH71-AC19 GH71-AC20 "Choose folder…" sets the place, '
      'Cancel changes nothing, and "Use iCloud Drive" sets it back', (
    tester,
  ) async {
    final app = TestApp(
      backup: true,
      backupPlace: Directory('/Users/test/iCloud/Atode Backups'),
    );
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Back up all links on a schedule'), findsOneWidget);
    expect(find.byKey(const Key('backup-use-icloud')), findsNothing);

    // GH71-AC20: Cancel.
    await tester.ensureVisible(find.byKey(const Key('backup-choose-folder')));
    await tester.tap(find.byKey(const Key('backup-choose-folder')));
    await tester.pumpAndSettle();
    expect(app.pickFolderPrompts, ['Choose the folder for Atode backups']);
    expect(find.text('/Users/test/iCloud/Atode Backups'), findsOneWidget);
    expect(
      (app.area.values[DesktopBackup.storageKey] as Map?)?['folder'],
      isNull,
    );

    // GH71-AC16: a folder.
    app.pickedFolder = '/Users/test/Google Drive/My Drive';
    await tester.tap(find.byKey(const Key('backup-choose-folder')));
    await tester.pumpAndSettle();
    expect(
      find.text('/Users/test/Google Drive/My Drive/Atode Backups'),
      findsOneWidget,
    );
    expect(
      (app.area.values[DesktopBackup.storageKey]! as Map)['folder'],
      '/Users/test/Google Drive/My Drive',
    );

    // GH71-AC19: back to iCloud Drive.
    await tester.ensureVisible(find.byKey(const Key('backup-use-icloud')));
    await tester.tap(find.byKey(const Key('backup-use-icloud')));
    await tester.pumpAndSettle();
    expect(find.text('/Users/test/iCloud/Atode Backups'), findsOneWidget);
    expect(find.byKey(const Key('backup-use-icloud')), findsNothing);
  });

  testWidgets('GH71-AC7 GH71-AC9 with iCloud Drive off, "Back up now" shows '
      'the reason', (tester) async {
    final app = TestApp(backup: true);
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('No backup yet.'), findsOneWidget);
    expect(find.text('iCloud Drive is off on this Mac.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('backup-now')));
    await tester.tap(find.byKey(const Key('backup-now')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('failed: iCloud Drive is off on this Mac.'),
      findsOneWidget,
    );
  });

  /// A backup folder with a backup of two synthetic links.
  Future<(Directory, BackupWritten)> backupPlace(WidgetTester tester) async {
    final place = Directory.systemTemp.createTempSync('atode-desktop-gh72-');
    addTearDown(() => place.deleteSync(recursive: true));
    final written = await tester.runAsync(
      () => BackupFolder(place).write(
        buildBackup(
          records: {
            for (final path in ['a', 'b'])
              'https://example.com/$path': Link(
                url: 'https://example.com/$path',
                normalizedUrl: 'https://example.com/$path',
                title: 'Synthetic $path',
                savedAt: DateTime.utc(2026, 12, 1),
                source: LinkSource.manual,
              ).toJson(),
          },
          createdAt: DateTime.utc(2026, 12, 14, 21),
          device: 'desktop-macos',
          appVersion: '0.4.0',
        ),
      ),
    );
    return (place, written! as BackupWritten);
  }

  /// Taps [key], and waits for the restore step to end. The step reads
  /// files in real time, and its sync waits on futures of the fake zone,
  /// so the wait switches between real time and pumps.
  Future<void> tapRestoreStep(
    WidgetTester tester,
    TestApp app,
    String key,
  ) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    var started = false;
    void watch() => started |= app.controller.restore?.working ?? false;
    app.controller.addListener(watch);
    addTearDown(() => app.controller.removeListener(watch));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.byKey(Key(key))));
    for (var i = 0; i < 100; i++) {
      if (started && app.controller.restore?.working == false) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(started, isTrue, reason: 'the tap on $key started no step');
    expect(app.controller.restore?.working, isFalse, reason: '$key hangs');
    await tester.pumpAndSettle();
  }

  testWidgets('GH72-AC11 GH72-AC12 "Restore…" lists the backups, shows the '
      'plan, and restores', (tester) async {
    final (place, written) = await backupPlace(tester);
    final app = TestApp(backup: true, backupPlace: place);
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('restore-open')));
    await tester.tap(find.byKey(const Key('restore-open')));
    await tester.pumpAndSettle();

    final time = DateTime.utc(
      2026,
      12,
      14,
      21,
    ).toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ');
    expect(find.text('$time · desktop-macos · 2 links'), findsOneWidget);
    expect(find.text('Open a backup folder…'), findsOneWidget);
    expect(find.byKey(const Key('restore-run')), findsNothing);

    await tapRestoreStep(tester, app, 'restore-backup-${written.name}');
    expect(find.text('Add: 2'), findsOneWidget);
    expect(find.text('Merge: 0'), findsOneWidget);
    expect(find.text('Restore 2 links'), findsOneWidget);
    expect(app.server.states, isEmpty, reason: 'the plan writes nothing');

    await tapRestoreStep(tester, app, 'restore-run');
    expect(app.controller.restore!.error, isNull);
    expect(find.text('Restored: 2 links written.'), findsOneWidget);
    expect(app.server.states, hasLength(2));
    expect(find.byKey(const Key('restore-run')), findsNothing);
  });

  testWidgets('GH72-AC1 the restore view shows why a backup is damaged, '
      'and offers no restore', (tester) async {
    final (place, written) = await backupPlace(tester);
    File('${written.path}/links.json').writeAsStringSync('[]');
    final app = TestApp(backup: true, backupPlace: place);
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('restore-open')));
    await tester.tap(find.byKey(const Key('restore-open')));
    await tester.pumpAndSettle();
    await tapRestoreStep(tester, app, 'restore-backup-${written.name}');
    expect(find.textContaining('The backup is damaged'), findsOneWidget);
    expect(find.byKey(const Key('restore-run')), findsNothing);
  });

  testWidgets('GH71-AC9 an app with no backup shows no backup section', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Backup'), findsNothing);
  });

  testWidgets('GH30-AC4 sign out goes back to the sign-in screen and keeps '
      'the links', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/kept');
    await show(tester, app);
    await tester.tap(find.byKey(const Key('open-settings')));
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
    await tester.tap(find.byKey(const Key('sync-now')));
    await tester.pumpAndSettle();
    expect(find.text('The macOS Keychain is locked.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    app.vault.locked = false;
    await tester.tap(find.byKey(const Key('sync-now')));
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

  testWidgets('GH60-AC7 the app follows the system brightness', (tester) async {
    final app = TestApp();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await show(tester, app);
    final context = tester.element(find.text('Use a token instead'));
    expect(ShadTheme.of(context).brightness, Brightness.light);
    expect(ShadTheme.of(context).colorScheme, atodeLightTheme.colorScheme);
    expect(ShadTheme.of(context).radius, atodeLightTheme.radius);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    final dark = tester.element(find.text('Use a token instead'));
    expect(ShadTheme.of(dark).brightness, Brightness.dark);
    expect(ShadTheme.of(dark).colorScheme, atodeDarkTheme.colorScheme);
  });

  testWidgets('GH60-AC8 the root of the app is ShadApp with the Atode '
      'themes', (tester) async {
    await show(tester, TestApp());
    final root = tester.widget<ShadApp>(find.byType(ShadApp));
    expect(root.theme, atodeLightTheme);
    expect(root.darkTheme, atodeDarkTheme);
    expect(root.themeMode ?? ShadThemeMode.system, ShadThemeMode.system);
  });

  test('GH60-AC8 no file of lib imports a Material or Cupertino library', () {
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

  testWidgets('GH60-AC9 each icon button keeps its tooltip text as its '
      'semantic label', (tester) async {
    final handle = tester.ensureSemantics();
    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/one');
    await saveLocally(app, 'https://example.com/two', read: true);
    await show(tester, app);
    for (final (key, label) in [
      ('save-link', 'Save a link'),
      ('sync-now', 'Sync now'),
      ('open-settings', 'Settings'),
      ('mark-read', 'Mark as read'),
      ('archive', 'Archive'),
    ]) {
      expect(
        tester.getSemantics(find.byKey(Key(key))),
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
          of: find.byKey(Key(key)),
          matching: find.byType(ShadTooltip),
        ),
      );
      final shown = tooltip.builder(tester.element(find.byKey(Key(key))));
      expect((shown as Text).data, label, reason: key);
    }
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Mark as unread'), findsOneWidget);
    expect(find.byKey(const Key('mark-unread')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Copy the set-up line'), findsOneWidget);
    expect(find.byKey(const Key('copy-setup-line')), findsOneWidget);
    expect(find.byKey(const Key('settings-back')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('GH60-AC4 the screens load Inter from the theme package, and '
      'google_fonts reports no font that it could not load', (tester) async {
    final printed = <String>[];
    final before = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
    addTearDown(() => debugPrint = before);
    final overrides = _CountingOverrides();
    final beforeHttp = HttpOverrides.current;
    HttpOverrides.global = overrides;
    addTearDown(() => HttpOverrides.global = beforeHttp);

    final app = TestApp();
    await app.signInBefore();
    await saveLocally(app, 'https://example.com/one');
    await show(tester, app);
    Future<void> settleFonts() async {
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
      }
    }

    /// Each text on the screen is in Inter, the icons are in the Lucide
    /// font, and the set-up line is in a fixed-width font.
    void expectInter() {
      final texts = tester.widgetList<RichText>(find.byType(RichText));
      expect(texts, isNotEmpty);
      for (final text in texts) {
        final family = text.text.style?.fontFamily;
        expect(
          family,
          anyOf(startsWith('Inter'), contains('Lucide'), 'monospace'),
          reason: text.text.toPlainText(),
        );
      }
    }

    await settleFonts();
    expectInter();
    await tester.tap(find.byKey(const ValueKey('link-tile')));
    await tester.pumpAndSettle();
    await settleFonts();
    expectInter();
    await tester.tap(find.byKey(const Key('save-link')));
    await tester.pumpAndSettle();
    await settleFonts();
    expectInter();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    await settleFonts();
    expectInter();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await settleFonts();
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
}
