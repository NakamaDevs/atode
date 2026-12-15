/// GH-77: the desktop app with a library of 150,000 links
/// ([spec](../../docs/specs/gh-77-scale.md), Part 5). A measurement, not a
/// part of `mise run e2e`: it runs from `mise run desktop:scale` only,
/// on an Apple Silicon Mac.
///
/// It starts a local server, seeds the links in its database, and runs
/// `apps/desktop/integration_test/desktop_scale_test.dart`, which drives
/// the app window: sign-in, the first sync, a save, a change, a search,
/// and a second start. The app prints one `scale:` line for each step.
@Timeout(Duration(minutes: 60))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);

const libraryLinks = 150000;
const prefix = 'https://example.com/gh77/';

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

void main() {
  if (Platform.environment['ATODE_E2E_DESKTOP_SCALE'] != '1' ||
      Platform.environment['ATODE_E2E_SERVER_URL'] != null) {
    test(
      'GH-77 desktop scale',
      () {},
      skip:
          'Runs from mise run desktop:scale only, never against a deployed '
          'server.',
    );
    return;
  }

  late Directory temp;

  setUpAll(() async {
    expect(Platform.isMacOS, isTrue, reason: 'the run is for macOS');
    temp = Directory.systemTemp.createTempSync('atode-desktop-scale-');
    await server.setUp();
    await server.start();
  });

  tearDownAll(() async {
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH-77 the desktop app with a library of 150,000 links', () async {
    await server.seedLibrary(libraryLinks, prefix);
    final tokenFile = File(p.join(temp.path, 'token'))
      ..writeAsStringSync(server.token);
    await Process.run('chmod', ['600', tokenFile.path]);
    final home = p.join(temp.path, 'home');
    final process = await Process.start(
      'mise',
      [
        'exec',
        '--',
        'flutter',
        'test',
        '--suppress-analytics',
        'integration_test/desktop_scale_test.dart',
        '-d',
        'macos',
        '--dart-define=ATODE_SCALE_SERVER=${server.url}',
        '--dart-define=ATODE_SCALE_TOKEN_FILE=${tokenFile.path}',
        '--dart-define=ATODE_SCALE_HOME=$home',
        '--dart-define=ATODE_SCALE_PROFILE=scale-desktop-$run',
        '--dart-define=ATODE_SCALE_MCP_PROFILE=scale-desktop-mcp-$run',
        '--dart-define=ATODE_SCALE_LINKS=$libraryLinks',
        '--dart-define=ATODE_SCALE_PREFIX=$prefix',
      ],
      workingDirectory: p.join(root, 'apps', 'desktop'),
      environment: {'FLUTTER_SUPPRESS_ANALYTICS': 'true'},
    );
    final output = StringBuffer();
    await Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream.transform(utf8.decoder).transform(const LineSplitter()).forEach((
          line,
        ) {
          output.writeln(line);
          final text = line.trim();
          if (text.startsWith('scale:') ||
              RegExp(r'^\d\d:\d\d \+').hasMatch(text)) {
            expect(text, isNot(contains(server.token)));
            print(text);
          }
        }),
    ]);
    expect(await process.exitCode, 0, reason: '$output');
    tokenFile.deleteSync();

    // The profile folder has the library in bucket files, and no old file.
    final profile = Directory(p.join(home, 'scale-desktop-$run'));
    final names = [
      for (final entity in profile.listSync()) p.basename(entity.path),
    ];
    expect(names, isNot(contains('atode.links.v1.json')));
    final buckets = names.where((name) => name.startsWith('bucket-')).length;
    final bytes = profile.listSync().whereType<File>().fold<int>(
      0,
      (sum, file) => sum + file.lengthSync(),
    );
    print(
      'scale: profile folder: $buckets bucket files, '
      '${(bytes / 1048576).toStringAsFixed(1)} MiB',
    );
    expect(buckets, 256);
  });
}
