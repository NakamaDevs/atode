/// GH72-AC13: a lost database comes back from a backup.
///
/// A CLI profile syncs synthetic links from a local server and writes a
/// backup. The server then loses its whole database. The profile restores
/// the backup into the new, empty account, and each link comes back with
/// every field. A second restore changes nothing.
///
/// It runs against a local server only. It opens no window: the CLI gets
/// its token from ATODE_TOKEN, so it never reads the Keychain.
@Timeout(Duration(minutes: 8))
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);
final evidence = p.join(root, 'build', 'evidence');
final log = StringBuffer();

late Directory temp;
late String binary;

void say(String line) {
  log.writeln(line);
  // ignore: avoid_print
  print(line);
}

typedef Result = ({int code, String out, String err});

Future<Result> atode(List<String> arguments) async {
  final result = await Process.run(
    binary,
    arguments,
    environment: {
      for (final entry in Platform.environment.entries)
        if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
      'ATODE_HOME': p.join(temp.path, 'home'),
      'ATODE_PROFILE': 'gh72',
      'ATODE_TOKEN': server.token,
    },
    includeParentEnvironment: false,
  );
  final out = '${result.stdout}';
  final err = '${result.stderr}';
  expect(out, isNot(contains(server.token)));
  expect(err, isNot(contains(server.token)));
  return (code: result.exitCode, out: out, err: err);
}

Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {for (final state in states.states) state.key: state};
  } finally {
    client.close();
  }
}

/// 40 synthetic links on example hosts. Each fourth one has GoodLinks
/// data, and the fields vary.
List<LinkState> syntheticStates() {
  final saved = DateTime.utc(2026, 12, 1, 8);
  return [
    for (var i = 1; i <= 40; i++)
      () {
        final at = saved.add(Duration(minutes: i));
        final link = Link(
          url: 'https://example.com/gh72/$i',
          normalizedUrl: 'https://example.com/gh72/$i',
          title: 'Synthetic restore link $i',
          savedAt: at,
          source: i.isEven ? LinkSource.chromeExtension : LinkSource.manual,
          tags: ['gh72', if (i % 3 == 0) 'third'],
          favorite: i % 5 == 0,
          readAt: i % 2 == 0 ? at.add(const Duration(hours: 1)) : null,
          archivedAt: i % 7 == 0 ? at.add(const Duration(hours: 2)) : null,
          customAttributes: i % 4 == 0
              ? {
                  'goodlinks': {
                    'source': 'goodlinks',
                    'importedAt': '2026-12-10T00:00:00.000Z',
                    'fields': {'author': 'Synthetic author $i', 'wordCount': i},
                    'highlights': [
                      {'text': 'Synthetic highlight $i'},
                    ],
                  },
                }
              : const {},
        );
        final changed = at.add(const Duration(hours: 3));
        return LinkState(
          link: link,
          readChangedAt: changed,
          archivedChangedAt: changed,
          tagsChangedAt: at,
          favoriteChangedAt: at,
          attributesChangedAt: at,
        );
      }(),
  ];
}

void main() {
  if (server.deployed != null) {
    test(
      'GH72-AC13',
      () {},
      skip: 'It drops the database, so it runs against a local server only.',
    );
    return;
  }

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-gh72-e2e-');
    final given = Platform.environment['ATODE_E2E_CLI_BINARY'] ?? '';
    if (given.isNotEmpty) {
      binary = given;
    } else {
      binary = p.join(temp.path, 'atode');
      final compiled = await Process.run(Platform.resolvedExecutable, [
        'compile',
        'exe',
        '--output',
        binary,
        p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
      ]);
      expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
    }
    await server.setUp();
    await server.start();
  });

  tearDownAll(() async {
    Directory(evidence).createSync(recursive: true);
    File(p.join(evidence, 'gh72-restore-output.txt')).writeAsStringSync('$log');
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH72-AC13: a lost database comes back from a backup', () async {
    say(
      'Atode GH72-AC13 evidence, ${DateTime.now().toUtc().toIso8601String()}',
    );
    say('server: local, run database ${server.database}');

    final login = await atode(['login', '--token', '--server', server.url]);
    expect(login.code, 0, reason: login.err);

    final client = server.client();
    try {
      await ServerpodSyncBackend(client.link).pushStates(syntheticStates());
    } finally {
      client.close();
    }
    final before = await serverStates();
    say('1. The account has ${before.length} synthetic links.');
    expect(before, hasLength(40));

    final sync = await atode(['sync']);
    expect(sync.code, 0, reason: sync.err);

    final folder = p.join(temp.path, 'Atode Backups');
    final backup = await atode(['backup', folder, '--json']);
    expect(backup.code, 0, reason: backup.err);
    final written = (jsonDecode(backup.out) as Map)['backup'] as Map;
    final path = written['path']! as String;
    final problems = await BackupFolder(Directory(folder))
        .check(written['name']! as String);
    say(
      '2. atode backup wrote ${written['name']} with '
      '${written['linkCount']} links. Manifest check: '
      '${problems.isEmpty ? 'passed' : problems.join(' ')}.',
    );
    expect(written['linkCount'], 40);
    expect(problems, isEmpty);

    await server.loseDatabase();
    final lost = await serverStates();
    say(
      '3. The server lost its database. The account has ${lost.length} links.',
    );
    expect(lost, isEmpty);

    final dry = await atode(['restore', path, '--dry-run', '--json']);
    expect(dry.code, 0, reason: dry.err);
    final plan = (jsonDecode(dry.out) as Map)['plan'];
    say('4. The plan of atode restore --dry-run: ${jsonEncode(plan)}');
    expect(plan, {
      'add': 40,
      'merge': 0,
      'same': 0,
      'deleted': 0,
      'notValid': 0,
      'tooLarge': 0,
      // The backup of this run has no article text (GH41-AC46).
      'articles': {'add': 0, 'kept': 0, 'noLink': 0},
    });
    expect(await serverStates(), isEmpty, reason: 'a dry run writes nothing');

    final restore = await atode(['restore', path, '--yes', '--json']);
    expect(restore.code, 0, reason: restore.err);
    say(
      '5. atode restore --yes wrote ${(jsonDecode(restore.out) as Map)['written']} links.',
    );

    final after = await serverStates();
    var equal = 0;
    for (final MapEntry(:key, :value) in before.entries) {
      final back = after[key];
      if (back != null &&
          !back.isDeleted &&
          jsonEncode(back.link.toJson()) == jsonEncode(value.link.toJson())) {
        equal++;
      }
    }
    say(
      '6. The account has ${after.length} links. $equal of ${before.length} '
      'equal the link before the loss in every field, customAttributes '
      'included.',
    );
    expect(after, hasLength(40));
    expect(equal, 40);

    final again = await atode(['restore', path, '--yes', '--json']);
    expect(again.code, 0, reason: again.err);
    final second = jsonDecode(again.out) as Map;
    say(
      '7. A second restore: plan ${jsonEncode(second['plan'])}, '
      'written ${second['written']}.',
    );
    expect(second['written'], 0);
    expect((second['plan'] as Map)['same'], 40);
  });
}
