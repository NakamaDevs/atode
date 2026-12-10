/// GH-28 end-to-end check: the script of the Alfred workflow, with the
/// compiled `atode` binary, against a real local Atode server (GH28-AC10),
/// the search time of GH28-AC5, and the token check of GH28-AC12.
///
/// The check runs `apps/alfred_workflow/atode.sh` with the same arguments
/// and variables that Alfred gives it. It does not start Alfred, a
/// browser, or a dialog: a fake `osascript` gives the pasted token and the
/// frontmost tab. Every link is synthetic. The check never runs against a
/// deployed server.
///
/// On macOS the token goes to the real login Keychain under a profile
/// name made for this run, never the profile `alfred`, and the logout of
/// the workflow deletes it at the end.
@Timeout(Duration(minutes: 8))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();
final profile = 'e2e-$run';
final base = 'https://atode-e2e.example/alfred/$run';

late Directory temp;
late String binary;
late String workflow;
var hasVault = false;
final outputs = StringBuffer();

const fakeOsascript = r'''#!/bin/sh
# In place of the dialog and the browser: the pasted token and the tab.
if [ "$1" = "-l" ]; then
  printf '%s\n' "${FAKE_TAB:-{\}}"
  exit 0
fi
cat >/dev/null
printf '%s\n' "$FAKE_PASTED"
''';

typedef Result = ({int code, String out, String err, Duration time});

/// Runs `atode.sh` as Alfred does: in the workflow folder, with the
/// variables of the workflow in the environment.
Future<Result> alfred(
  List<String> arguments, {
  Map<String, String> variables = const {},
}) async {
  final environment = {
    'PATH': '${p.join(temp.path, 'bin')}:/usr/bin:/bin',
    'HOME': Platform.environment['HOME'] ?? temp.path,
    for (final name in ['DBUS_SESSION_BUS_ADDRESS', 'XDG_RUNTIME_DIR'])
      name: ?Platform.environment[name],
    'ATODE_HOME': p.join(temp.path, 'home'),
    if (!hasVault) 'ATODE_TOKEN': server.token,
    'atode_path': binary,
    'atode_profile': profile,
    'server_url': server.url,
    ...variables,
  };
  final watch = Stopwatch()..start();
  final result = await Process.run(
    './atode.sh',
    arguments,
    workingDirectory: workflow,
    environment: environment,
    includeParentEnvironment: false,
  );
  watch.stop();
  final out = result.stdout as String;
  final err = result.stderr as String;
  outputs
    ..writeln(out)
    ..writeln(err);
  expect(out, isNot(contains(server.token)));
  expect(err, isNot(contains(server.token)));
  return (code: result.exitCode, out: out, err: err, time: watch.elapsed);
}

/// The items of a search, as Alfred reads them.
Future<List<Map<String, Object?>>> search(String words) async {
  final result = await alfred(['search', words]);
  expect(result.code, 0, reason: result.err);
  final document = jsonDecode(result.out) as Map<String, Object?>;
  return (document['items']! as List).cast<Map<String, Object?>>();
}

Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {for (final state in states.states) state.link.url: state};
  } finally {
    client.close();
  }
}

Future<void> otherClientUpdates(List<LinkState> states) async {
  final client = server.client();
  try {
    await ServerpodSyncBackend(client.link).pushStates(states);
  } finally {
    client.close();
  }
}

Link synthetic(String path, String title, {int minute = 0}) => Link.capture(
  url: '$base/$path',
  title: title,
  savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: minute)),
  source: LinkSource.chromeExtension,
);

/// Tries [check] until it is true: the sync after a search runs in the
/// background.
Future<void> eventually(Future<bool> Function() check, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (!await check()) {
    if (DateTime.now().isAfter(end)) fail('Timed out: $what');
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

void main() {
  if (server.deployed != null) {
    test(
      'GH28-AC10: the Alfred workflow E2E',
      () {},
      skip: 'It runs against a local server only, never a deployed one.',
    );
    return;
  }

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-alfred-e2e-');
    binary = p.join(temp.path, 'atode');
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      '--output',
      binary,
      p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
    ]);
    expect(compiled.exitCode, 0, reason: '${compiled.stderr}');

    // The workflow as Alfred has it after an import: the built file,
    // unpacked.
    final out = p.join(temp.path, 'build');
    final built = await Process.run(
      'python3',
      [p.join(root, 'scripts', 'alfred_build.py')],
      environment: {'ATODE_ALFRED_OUT': out},
    );
    expect(built.exitCode, 0, reason: '${built.stderr}');
    final file = Directory(out)
        .listSync()
        .whereType<File>()
        .singleWhere((file) => file.path.endsWith('.alfredworkflow'));
    workflow = p.join(temp.path, 'workflow');
    final unzip = await Process.run('unzip', ['-q', file.path, '-d', workflow]);
    expect(unzip.exitCode, 0, reason: '${unzip.stderr}');

    final bin = Directory(p.join(temp.path, 'bin'))..createSync();
    final osascript = File(p.join(bin.path, 'osascript'))
      ..writeAsStringSync(fakeOsascript);
    await Process.run('chmod', ['755', osascript.path]);

    if (Platform.isMacOS) {
      hasVault = true;
    } else {
      hasVault =
          Platform.environment.containsKey('DBUS_SESSION_BUS_ADDRESS') &&
          (await Process.run('sh', [
                '-c',
                'command -v secret-tool',
              ])).exitCode ==
              0;
    }
    await server.setUp();
    await server.start();
    print('workflow file: ${p.basename(file.path)}');
    print('vault: ${hasVault ? 'of the system' : 'none; ATODE_TOKEN'}');
  });

  tearDownAll(() async {
    if (hasVault) await alfred(['logout']);
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH28-AC4: before the sign-in, the search gives the one item that '
      'signs in', () async {
    if (!hasVault) return;
    final items = await search('anything');
    expect(items.single['title'], 'Sign in to Atode');
    expect(items.single['variables'], {'action': 'login'});
  });

  test('GH28-AC9: Enter on that item asks for a token and signs in; a '
      'wrong token is refused', () async {
    if (hasVault) {
      final refused = await alfred(
        ['act', ''],
        variables: {
          'action': 'login',
          'FAKE_PASTED': 'atode_not-the-token-of-this-server-0000',
        },
      );
      expect(refused.out, 'The server refused the token.\n');
      expect((await search('x')).single['title'], 'Sign in to Atode');
    }
    final login = await alfred(
      ['act', ''],
      variables: {'action': 'login', 'FAKE_PASTED': server.token},
    );
    print('login: ${login.out.trim()}');
    expect(login.out, 'Signed in to Atode\n');
    expect(login.err, isEmpty);
  });

  test('GH28-AC8, GH28-AC10: asave with a URL, and asave with the '
      'frontmost tab, store the links on the server', () async {
    final typed = await alfred(['save', '$base/typed']);
    print('asave <url>: ${typed.out.trim()}');
    expect(typed.out, 'Saved\n');

    final tab = await alfred(
      ['save', ''],
      variables: {
        'FAKE_TAB': jsonEncode({
          'url': '$base/tab',
          'title': 'Synthetic tab "one" \$HOME',
        }),
      },
    );
    print('asave: ${tab.out.trim()}');
    expect(tab.out, 'Saved\n');

    final again = await alfred(['save', '$base/typed']);
    expect(again.out, 'Already saved\n');
    final none = await alfred(['save', '']);
    expect(none.out, 'No link to save\n');

    final states = await serverStates();
    expect(states.keys.toSet(), {'$base/typed', '$base/tab'});
    expect(states['$base/tab']!.link.title, 'Synthetic tab "one" \$HOME');
  });

  test('GH28-AC3, GH28-AC6, GH28-AC10: the search finds a link of another '
      'client after its background sync', () async {
    await otherClientUpdates([
      LinkState.created(synthetic('other', 'Quokka from the extension')),
    ]);
    await eventually(
      () async => (await search('quokka')).first['title'] != 'No links match',
      'the link of the other client is in the search',
    );
    final item = (await search('QUOKKA extension')).single;
    print('search item: ${jsonEncode(item)}');
    expect(item['title'], 'Quokka from the extension');
    expect(item['subtitle'], '$base/other');
    expect(item['arg'], '$base/other');
    expect(item['quicklookurl'], '$base/other');
    expect((item['mods']! as Map).keys, ['cmd', 'alt']);

    final tab = (await search('synthetic tab')).single;
    expect(tab['arg'], '$base/tab');
  });

  test('GH28-AC3, GH28-AC10: Cmd+Enter marks the link as read, and '
      'Alt+Enter archives it, on the server too', () async {
    final read = await alfred(
      ['act', '$base/other'],
      variables: {'action': 'read'},
    );
    expect(read.out, 'Marked as read\n');
    final archived = await alfred(
      ['act', '$base/tab'],
      variables: {'action': 'archive'},
    );
    expect(archived.out, 'Archived\n');

    final states = await serverStates();
    expect(states['$base/other']!.link.readAt, isNotNull);
    expect(states['$base/tab']!.link.archivedAt, isNotNull);
    expect(states['$base/typed']!.link.readAt, isNull);
    // An archived link is not in the search.
    expect((await search('synthetic tab')).single['title'], 'No links match');
  });

  test('GH28-AC5: with 10,000 links in the local copy, the search of the '
      'workflow answers in under 200 ms', () async {
    await otherClientUpdates([
      for (var i = 0; i < 10000; i++)
        LinkState.created(
          synthetic(
            'bulk/$i',
            'Synthetic article $i about ${i.isEven ? 'dart' : 'postgres'}',
            minute: -1 - i,
          ),
        ),
    ]);
    final sync = await Process.run(
      binary,
      ['--profile', profile, 'sync'],
      environment: {
        'ATODE_HOME': p.join(temp.path, 'home'),
        if (!hasVault) 'ATODE_TOKEN': server.token,
      },
    );
    expect(sync.exitCode, 0, reason: '${sync.stderr}');

    final times = <int>[];
    for (var i = 0; i < 7; i++) {
      final result = await alfred(['search', 'ARTICLE dart']);
      final items = (jsonDecode(result.out) as Map)['items'] as List;
      expect(items, hasLength(30));
      times.add(result.time.inMilliseconds);
    }
    times.sort();
    print('search of 10,003 links through atode.sh, 7 runs, ms: $times');
    // The median, with the start of the shell and of the binary.
    expect(times[3], lessThan(200));
  });

  test('GH28-AC12: no output and no file of the workflow holds the '
      'token', () async {
    expect('$outputs', isNot(contains(server.token)));
    for (final file in Directory(
      workflow,
    ).listSync(recursive: true).whereType<File>()) {
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains(server.token)),
        reason: file.path,
      );
    }
    if (hasVault) {
      for (final file in Directory(
        p.join(temp.path, 'home'),
      ).listSync(recursive: true).whereType<File>()) {
        expect(
          latin1.decode(file.readAsBytesSync()),
          isNot(contains(server.token)),
          reason: file.path,
        );
      }
    }
  });

  test('atode-logout deletes the token, and the search asks for a sign-in '
      'again', () async {
    if (!hasVault) return;
    final logout = await alfred(['logout']);
    expect(logout.out, startsWith('Signed out of Atode.'));
    expect((await search('quokka')).single['title'], 'Sign in to Atode');
  });
}
