/// GH-39 end-to-end check: the compiled `atode` binary imports a synthetic
/// GoodLinks library into a real local Atode server (GH39-AC42), stops at
/// the link limit and resumes (GH39-AC24, GH39-AC25), stops on Ctrl-C
/// (GH39-AC33), and writes no link data to its output or its files
/// (GH39-AC39).
///
/// The library comes from the fake `goodlinks` executable of the CLI
/// package, which is compiled here. Every link is synthetic. The real
/// GoodLinks app is never started: each command gets `--goodlinks-bin`
/// with the path of the fake. The check never runs against a deployed
/// server.
///
/// On macOS the token goes to the real login Keychain under a profile
/// name made for this run, and `atode logout` deletes it at the end.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../packages/atode_cli/test/import/goodlinks/synthetic_library.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final serverEnvironment = <String, String>{
  // Under the 995 links of the library, so the first import stops.
  'ATODE_MAX_LINKS_PER_ACCOUNT': '150',
};
final server = AtodeServerHarness(root, serverEnvironment: serverEnvironment);

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();
final profile = 'e2e-$run';

/// A word in each URL, title, and tag of the library.
const marker = 'marker39';

/// The library of GH39-AC42, as the fake makes it from [fakeEnvironment].
final library = SyntheticLibrary.generate(
  count: 1000,
  sameSecond: [300],
  notHttp: 5,
  read: 10,
  starred: 10,
  tagged: 20,
  highlights: 30,
  articles: 600,
  largeArticles: 1,
  marker: marker,
);
const fakeEnvironment = {
  'FAKE_GOODLINKS_COUNT': '1000',
  'FAKE_GOODLINKS_SAME_SECOND': '300',
  'FAKE_GOODLINKS_NOT_HTTP': '5',
  'FAKE_GOODLINKS_READ': '10',
  'FAKE_GOODLINKS_STARRED': '10',
  'FAKE_GOODLINKS_TAGGED': '20',
  'FAKE_GOODLINKS_HIGHLIGHTS': '30',
  'FAKE_GOODLINKS_ARTICLES': '600',
  'FAKE_GOODLINKS_LARGE_ARTICLES': '1',
  'FAKE_GOODLINKS_MARKER': marker,
};

late Directory temp;
late String binary;
late String fake;
late String requestLog;
var hasVault = false;
final outputs = StringBuffer();

Map<String, String> environment([Map<String, String> more = const {}]) => {
  for (final entry in Platform.environment.entries)
    if (!entry.key.startsWith('ATODE_') &&
        !entry.key.startsWith('FAKE_GOODLINKS_'))
      entry.key: entry.value,
  'ATODE_HOME': p.join(temp.path, 'home'),
  'ATODE_PROFILE': profile,
  if (!hasVault) 'ATODE_TOKEN': server.token,
  ...fakeEnvironment,
  'FAKE_GOODLINKS_LOG': requestLog,
  ...more,
};

typedef Result = ({int code, String out, String err});

/// Runs the binary, and keeps its output for the privacy check.
Future<Result> atode(
  List<String> arguments, {
  String? input,
  Map<String, String> more = const {},
}) async {
  final process = await Process.start(
    binary,
    arguments,
    environment: environment(more),
    includeParentEnvironment: false,
  );
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  if (input != null) process.stdin.write(input);
  await process.stdin.close();
  final result = (code: await process.exitCode, out: await out, err: await err);
  outputs
    ..writeln(result.out)
    ..writeln(result.err);
  expect(result.out, isNot(contains(server.token)));
  expect(result.err, isNot(contains(server.token)));
  return result;
}

Future<Result> import(
  List<String> options, {
  Map<String, String> more = const {},
}) => atode([
  'import',
  'goodlinks',
  '--goodlinks-bin',
  fake,
  ...options,
], more: more);

Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {
      for (final state in states.states)
        if (!state.isDeleted) state.key: state,
    };
  } finally {
    client.close();
  }
}

/// The links of the library that the import sends with article text: the
/// mapped links with a text of at most 1 MiB.
final expectedArticles = [
  for (final source in library.links)
    if (mapGoodLinksLink(source) is Mapped &&
        library.articles[source.id] != null &&
        utf8.encode(library.articles[source.id]!).length <= 1024 * 1024)
      source,
].length;

/// The article text that the server holds for [keys], by key (GH-41
/// step 3).
Future<Map<String, ArticleData>> serverArticles(Iterable<String> keys) async {
  final client = server.client();
  try {
    final found = <String, ArticleData>{};
    final all = keys.toList();
    for (var i = 0; i < all.length; i += 50) {
      for (final article in await client.article.readMany(
        all.sublist(i, min(i + 50, all.length)),
      )) {
        found[article.normalizedUrl] = article;
      }
    }
    return found;
  } finally {
    client.close();
  }
}

Future<void> compile(String source, String output) async {
  final compiled = await Process.run(Platform.resolvedExecutable, [
    'compile',
    'exe',
    '--output',
    output,
    source,
  ]);
  expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
}

void main() {
  if (server.deployed != null) {
    test(
      'GH39-AC42: the GoodLinks import E2E',
      () {},
      skip: 'It runs against a local server only, never a deployed one.',
    );
    return;
  }

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-import-e2e-');
    binary = p.join(temp.path, 'atode');
    fake = p.join(temp.path, 'goodlinks');
    requestLog = p.join(temp.path, 'goodlinks-requests.log');
    final cli = p.join(root, 'packages', 'atode_cli');
    await compile(p.join(cli, 'bin', 'atode.dart'), binary);
    await compile(
      p.join(cli, 'test', 'import', 'goodlinks', 'fake_goodlinks.dart'),
      fake,
    );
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
    final login = await atode([
      'login',
      '--token',
      '--server',
      server.url,
    ], input: hasVault ? '${server.token}\n' : null);
    expect(login.code, 0, reason: login.err);
  });

  tearDownAll(() async {
    if (hasVault) await atode(['logout']);
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH39-AC35: the dry run counts the library and sends nothing', () async {
    final dry = await import(['--dry-run', '--json']);
    expect(dry.code, 0, reason: dry.err);
    final json = jsonDecode(dry.out) as Map<String, Object?>;
    print('dry run: ${dry.out.trim()}');
    expect(json['schema'], 'atode.cli.v1');
    expect(json['dryRun'], isTrue);
    expect(json['read'], 1000);
    expect(json['toSend'], 995);
    expect(json['skipped'], {'notHttp': 5, 'invalid': 0});
    expect(await serverStates(), isEmpty);
  });

  test('a real import asks first, and "no" sends nothing', () async {
    final asked = await atode([
      'import',
      'goodlinks',
      '--goodlinks-bin',
      fake,
    ], input: 'no\n');
    expect(asked.code, 1);
    expect(asked.err, contains('This import writes to ${server.url}'));
    expect(asked.err, contains('found 995 links to send'));
    expect(await serverStates(), isEmpty);
  });

  test('GH39-AC24: the import stops at the link limit of the account, '
      'with the code link_quota_exceeded', () async {
    final stopped = await import(['--yes', '--json']);
    print('at the limit of 150: exit ${stopped.code}: ${stopped.err.trim()}');
    expect(stopped.code, 3);
    expect(stopped.out, isEmpty);
    final error = jsonDecode(stopped.err) as Map<String, Object?>;
    expect(error['code'], 'link_quota_exceeded');
    expect(error['message'], contains('limit of 150 links'));
    expect(error['message'], contains('This run stored 100 new links'));
    expect(await serverStates(), hasLength(100));
  });

  test('GH39-AC25, GH39-AC42: after the limit is raised, the same command '
      'goes on, and the server holds the 995 links with their saved times, '
      'read times, favorites, and tags', () async {
    await server.stop();
    serverEnvironment['ATODE_MAX_LINKS_PER_ACCOUNT'] = '5000';
    await server.start();

    final done = await import(['--yes']);
    print(done.err.trim().split('\n').take(3).join('\n'));
    print(done.out.trim());
    expect(done.code, 0, reason: done.err);
    expect(done.out, contains('GoodLinks import finished.'));
    expect(done.out, contains('  read:           1000\n'));
    expect(done.out, contains('  new:            895\n'));
    expect(done.out, contains('  already stored: 100\n'));
    expect(done.out, contains('not-http 5'));

    final expected = {
      for (final source in library.links)
        if (mapGoodLinksLink(source) case Mapped(:final link))
          link.normalizedUrl: link,
    };
    expect(expected, hasLength(995));
    final states = await serverStates();
    expect(states.keys.toSet(), expected.keys.toSet());
    var read = 0;
    var favorites = 0;
    var tagged = 0;
    for (final entry in expected.entries) {
      final stored = states[entry.key]!.link;
      final link = entry.value;
      expect(stored.url, link.url);
      expect(stored.title, link.title);
      expect(stored.savedAt, link.savedAt, reason: link.url);
      expect(stored.readAt, link.readAt, reason: link.url);
      expect(stored.favorite, link.favorite, reason: link.url);
      expect(stored.tags, link.tags, reason: link.url);
      expect(stored.archivedAt, isNull);
      expect(stored.source.name, 'goodLinks');
      if (stored.readAt != null) read++;
      if (stored.favorite) favorites++;
      if (stored.tags.isNotEmpty) tagged++;
    }
    print(
      'server: ${states.length} links, $read read, $favorites favorites, '
      '$tagged with tags',
    );
    expect(read, greaterThanOrEqualTo(9));
    expect(favorites, greaterThanOrEqualTo(9));
    expect(tagged, greaterThanOrEqualTo(19));

    // GH41-AC21, GH41-AC22: the real server holds the goodlinks namespace
    // of each link: every field as GoodLinks gave it, and its highlights.
    final page = jsonDecode(
      library.answer(const [
        'link',
        'search',
        '--sort',
        'oldest-saved',
        '--limit',
        '1000',
      ]).stdout,
    ) as Map<String, Object?>;
    final raw = {
      for (final object in (page['data']! as List).cast<Map<String, Object?>>())
        object['url']! as String: object,
    };
    var highlights = 0;
    for (final entry in expected.entries) {
      final stored = states[entry.key]!.link.customAttributes;
      expect(stored.keys, ['goodlinks'], reason: entry.key);
      final value = stored['goodlinks']! as Map<String, Object?>;
      final fields = raw[entry.value.url]!;
      expect(value['fields'], fields, reason: entry.key);
      expect(value['source'], 'goodlinks');
      expect(value['importedAt'], isA<String>());
      final ofLink = [
        for (final h in library.highlights)
          if (h['linkID'] == fields['id']) h,
      ]..sort((a, b) => (a['id']! as String).compareTo(b['id']! as String));
      expect(value['highlights'], ofLink, reason: entry.key);
      highlights += ofLink.length;
    }
    print('server: $highlights highlights in the goodlinks namespace');
    expect(highlights, greaterThan(0));

    // GH41-AC37: the real server holds the cached article text of each
    // link, byte for byte, with source "goodlinks". The one text of 1 MiB
    // and 1 byte is not stored.
    final articles = await serverArticles(expected.keys);
    var none = 0;
    var tooLarge = 0;
    for (final source in library.links) {
      if (mapGoodLinksLink(source) case Mapped(:final link)) {
        final text = library.articles[source.id];
        final stored = articles[link.normalizedUrl];
        if (text == null) {
          none++;
          expect(stored, isNull, reason: link.normalizedUrl);
        } else if (utf8.encode(text).length > 1024 * 1024) {
          tooLarge++;
          expect(stored, isNull, reason: link.normalizedUrl);
        } else {
          expect(stored!.markdown, text, reason: link.normalizedUrl);
          expect(stored.source, 'goodlinks');
          expect(stored.bytes, utf8.encode(text).length);
        }
      }
    }
    print(
      'server: ${articles.length} articles, $none links with no text, '
      '$tooLarge too large',
    );
    expect(articles, hasLength(expectedArticles));
    expect(tooLarge, 1);

    // GoodLinks got only the read-only "link search", "highlight search",
    // and "link content --auto-download false" requests (GH39-AC1,
    // GH41-AC23).
    final lines = File(requestLog).readAsLinesSync();
    final content = RegExp(
      r'^link content [0-9a-f]{32} --format markdown --auto-download false$',
    );
    for (final line in lines) {
      expect(
        line,
        anyOf(
          startsWith('link search --sort oldest-saved '),
          startsWith('highlight search --sort oldest '),
          matches(content),
        ),
      );
    }
    expect(lines.where((l) => l.startsWith('highlight search')), isNotEmpty);
    expect(lines.where(content.hasMatch), isNotEmpty);
  });

  test('GH39-AC42: a second run stores no new link', () async {
    final again = await import(['--yes', '--json']);
    expect(again.code, 0, reason: again.err);
    final json = jsonDecode(again.out) as Map<String, Object?>;
    print('second run: ${again.out.trim()}');
    expect(json['new'], 0);
    expect(json['read'], 0, reason: 'it reads from the last saved time');

    final full = await import(['--yes', '--json', '--restart']);
    final all = jsonDecode(full.out) as Map<String, Object?>;
    print('second run with --restart: ${full.out.trim()}');
    expect(all['read'], 1000);
    expect(all['new'], 0);
    expect(all['alreadyStored'], 995);
    expect(await serverStates(), hasLength(995));
    // GH41-AC38: the second run changes no article.
    final articles = all['articles']! as Map<String, Object?>;
    expect(articles['stored'], 0);
    expect(articles['unchanged'], expectedArticles);
    expect(articles['tooLarge'], 1);
  });

  test('GH39-AC33: Ctrl-C stops the import after the request that runs, '
      'with exit code 130, and the same command goes on', () async {
    final process = await Process.start(
      binary,
      // The fake waits 400 ms for each request. With article reads, page 1
      // takes 1,000 more requests, so this test of the signal reads none.
      [
        'import',
        'goodlinks',
        '--goodlinks-bin',
        fake,
        '--yes',
        '--restart',
        '--no-articles',
        // The default page of 1,000 reads the library in one page; the
        // signal must come before the end.
        '--page-size',
        '250',
      ],
      environment: environment({'FAKE_GOODLINKS_SLOW_MS': '400'}),
      includeParentEnvironment: false,
    );
    await process.stdin.close();
    final out = process.stdout.transform(utf8.decoder).join();
    final errLines = <String>[];
    final errDone = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) {
          errLines.add(line);
          // After the first page is safe, the person presses Ctrl-C.
          if (line.startsWith('page 1:')) {
            process.kill(ProcessSignal.sigint);
          }
        });
    final code = await process.exitCode.timeout(const Duration(minutes: 2));
    await errDone;
    final text = await out;
    outputs
      ..writeln(text)
      ..writeln(errLines.join('\n'));
    print('after Ctrl-C: exit $code\n${text.trim()}\n${errLines.last}');
    expect(code, 130);
    expect(text, startsWith('GoodLinks import stopped before the end.'));
    expect(errLines.last, contains('The import stopped on a signal'));
    final pages = errLines.where((line) => line.startsWith('page ')).length;
    expect(pages, lessThan(5), reason: 'it stopped before the end');
    final checkpoint = File(
      p.join(temp.path, 'home', profile, 'import', 'goodlinks.json'),
    );
    final saved = jsonDecode(checkpoint.readAsStringSync()) as Map;
    expect(saved['finishedAt'], isNull);
    expect((saved['counts'] as Map)['pages'], pages);

    final resumed = await import(['--yes', '--json', '--no-articles']);
    expect(resumed.code, 0, reason: resumed.err);
    final json = jsonDecode(resumed.out) as Map<String, Object?>;
    expect(json['resumed'], isTrue);
    expect(json['read'], 1000);
    expect(json['new'], 0);
    expect(await serverStates(), hasLength(995));
  });

  test('GH39-AC39: no URL, title, tag, or token is in the output of any '
      'run, or in a file that stays', () async {
    final skipped = await import(['--dry-run', '--show-skipped']);
    final lines = skipped.out.split('\n');
    expect(
      lines.where((line) => line.startsWith('skipped ')),
      hasLength(6),
      reason: skipped.out,
    );
    expect(lines.where((line) => line.endsWith(' not-http')), hasLength(5));
    expect(
      lines.where((line) => line.endsWith(' article-too-large')),
      hasLength(1),
    );
    final broken = await import(
      [
        '--yes',
        '--restart',
        '--goodlinks-retries',
        '3',
        '--goodlinks-pause',
        '0',
      ],
      more: {'FAKE_GOODLINKS_COUNT': 'not a number'},
    );
    expect(broken.code, 3);
    expect(broken.err, contains('Check that GoodLinks for macOS runs'));

    final text = '$outputs';
    final files = [
      for (final file in Directory(
        p.join(temp.path, 'home'),
      ).listSync(recursive: true).whereType<File>())
        file.readAsStringSync(),
    ].join('\n');
    for (final secret in [marker, 'example.', 'Synthetic', server.token]) {
      expect(text, isNot(contains(secret)), reason: 'output: $secret');
      expect(files, isNot(contains(secret)), reason: 'files: $secret');
    }
    expect(
      Directory(p.join(temp.path, 'home'))
          .listSync(recursive: true)
          .where((entity) => entity.path.endsWith('.tmp')),
      isEmpty,
    );
  });
}
