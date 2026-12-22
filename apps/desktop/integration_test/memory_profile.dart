// Measures the memory of the app with a large library in a profile build
// (GH-94).
//
//     flutter run --profile -d macos -t integration_test/memory_profile.dart
//
// It writes synthetic links with about 1 KiB of attributes each into a
// temporary folder, opens the app on them, and prints the memory after each
// step on a line that starts with "memory:". It reads no saved link and no
// token, and it has no server, so a search uses the local copy.
import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/backup.dart';
import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';

/// A folder that `packages/atode_cli/tool/profile_scale.dart fill` made as
/// `<folder>/desktop`. The app then starts with no memory of the fill.
const _home = String.fromEnvironment('ATODE_SYNTHETIC_HOME');

const _count = int.fromEnvironment('LINKS', defaultValue: 150000);

/// The same words in each summary would make the text shorter in memory
/// than the text of a real library.
Link _link(int i) =>
    Link.capture(
      url: 'https://site${i % 900}.example/articles/$i',
      title: 'Synthetic link $i with a title of a usual length',
      savedAt: DateTime.utc(2015).add(Duration(minutes: 20 * i)),
      source: LinkSource.goodLinks,
    ).copyWith(
      customAttributes: {
        'goodlinks': {
          'source': 'goodlinks',
          'summary': 'Summary $i. ${'word$i ' * 90}',
          'fields': {'author': 'Author $i', 'wordCount': 1200 + i % 900},
        },
      },
    );

/// Holds no token, so this program never reads the Keychain.
class _NoVault implements TokenVault {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('This program has no vault.');
}

void _print(String line) => debugPrint('memory: $line');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useBundledFonts();
  final folder = Directory.systemTemp.createTempSync('atode-memory-');
  try {
    await _run(folder.path);
  } on Object catch (error) {
    _print('failed: $error');
  } finally {
    folder.deleteSync(recursive: true);
    _print('done');
  }
}

Future<void> _run(String folder) async {
  final home = _home.isEmpty ? folder : _home;
  final controller = await openDesktop(
    environment: {'ATODE_HOME': home, 'HOME': folder},
    executable: Platform.resolvedExecutable,
    operatingSystem: Platform.operatingSystem,
    vault: _NoVault(),
    binary: '/usr/bin/false',
  );
  controller.signedIn = true;
  final store = controller.service.store;
  if (_home.isEmpty) {
    for (var start = 0; start < _count; start += 5000) {
      await store.writeAll(
        put: [
          for (var i = start; i < start + 5000 && i < _count; i++) _link(i),
        ],
      );
    }
  }
  runApp(AtodeDesktopApp(controller: controller, openUrl: (_) {}));

  Future<void> step(String label, Future<void> Function() body) async {
    final watch = Stopwatch()..start();
    await body();
    final took = watch.elapsedMilliseconds;
    await Future<void>.delayed(const Duration(seconds: 2));
    _print(
      '$label: $took ms, ${controller.window.length} rows, '
      'rss ${ProcessInfo.currentRss >> 20} MiB, '
      'peak ${ProcessInfo.maxRss >> 20} MiB',
    );
  }

  await step('list', controller.refresh);
  await step('list again', controller.refresh);
  await step('search, one match', () => controller.setQuery('77777'));
  await step('search, every link', () => controller.setQuery('title usual'));
  await step('clear the search', () => controller.setQuery(''));
  final backups = Directory('$folder/backups')..createSync();
  await step('backup', () async {
    final result = await DesktopBackup(
      area: controller.service.area,
      place: Directory('${backups.path}/Atode'),
      device: 'profile',
      sync: () async {},
    ).now();
    _print('$result');
  });
  await step('list after the backup', controller.refresh);
}
