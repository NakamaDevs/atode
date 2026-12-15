/// The `link.find` check of the deployed server (GH97-AC22 to AC24).
///
/// `scripts/e2e-deployed.sh` runs it in the synthetic test account:
///
/// ```sh
/// dart run tool/find_check.dart seed-sql <account> <client>  # SQL to stdout
/// ATODE_HOME=<scratch> ATODE_TOKEN=<token> \
///   dart run tool/find_check.dart check <server URL>
/// ```
///
/// `check` calls `link.find` through [AtodeService.findLinks], the code of
/// the desktop app, and prints one PASS or FAIL line for each check, with
/// counts and times only. The token comes from `ATODE_TOKEN`, so it reads
/// no Keychain entry and rotates no token. The profile is a folder under
/// the scratch `ATODE_HOME`.
library;

import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show LinkQuery;

/// One search or filter and the count of seeded links that it finds.
final class FindCheck {
  const FindCheck(this.name, this.query, this.count);

  final String name;
  final LinkQuery query;
  final int count;
}

const _author = '{"goodlinks":{"fields":{"author":"Findcheck Author"}}}';

/// The checks over the links of [seedSql]. Each filter goes with the word
/// "findcheck", so a link that an earlier step of the run left does not
/// change a count.
final checks = <FindCheck>[
  FindCheck('text, each seeded link', LinkQuery(text: 'findcheck'), 4),
  FindCheck('text, a word of a note', LinkQuery(text: 'osprey'), 1),
  FindCheck('text, a word of a highlight', LinkQuery(text: 'heron'), 1),
  FindCheck('text, a word of an article', LinkQuery(text: 'plover'), 1),
  FindCheck('text, a word of a deleted link', LinkQuery(text: 'kestrel'), 0),
  FindCheck('text, two words', LinkQuery(text: 'findcheck plover'), 1),
  FindCheck(
    'unread, not archived',
    LinkQuery(text: 'findcheck', read: false, archived: false),
    2,
  ),
  FindCheck(
    'read, not archived',
    LinkQuery(text: 'findcheck', read: true, archived: false),
    1,
  ),
  FindCheck('archived', LinkQuery(text: 'findcheck', archived: true), 1),
  FindCheck('tag', LinkQuery(text: 'findcheck', tags: ['fc-one']), 1),
  FindCheck(
    'with highlights',
    LinkQuery(text: 'findcheck', hasHighlights: true),
    1,
  ),
  FindCheck(
    'without highlights',
    LinkQuery(text: 'findcheck', hasHighlights: false),
    3,
  ),
  FindCheck(
    'with article text',
    LinkQuery(text: 'findcheck', hasArticle: true),
    1,
  ),
  FindCheck(
    'without article text',
    LinkQuery(text: 'findcheck', hasArticle: false),
    3,
  ),
  FindCheck('source manual', LinkQuery(text: 'findcheck', source: 'manual'), 1),
  FindCheck(
    'source chromeExtension',
    LinkQuery(text: 'findcheck', source: 'chromeExtension'),
    1,
  ),
  FindCheck(
    'source goodLinks',
    LinkQuery(text: 'findcheck', source: 'goodLinks'),
    2,
  ),
  FindCheck(
    'saved in 2020',
    LinkQuery(
      text: 'findcheck',
      savedFrom: DateTime.utc(2020),
      savedBefore: DateTime.utc(2021),
    ),
    1,
  ),
  FindCheck('attribute', LinkQuery(text: 'findcheck', attributes: _author), 2),
  FindCheck(
    'attribute and a highlight word',
    LinkQuery(text: 'heron', attributes: _author),
    1,
  ),
];

/// Pages of one link give the same links, in the same order, as one page.
final pagingCheck = FindCheck(
  'pages of one link',
  LinkQuery(text: 'findcheck'),
  4,
);

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// The SQL that gives the test [account] the links of [checks]. Each
/// statement names [account]; each URL is on `find-check.example`.
String seedSql(String account, String client) {
  if (!_uuid.hasMatch(account) || !_uuid.hasMatch(client)) {
    throw ArgumentError('The account and the client must be UUIDs.');
  }
  const now = "(now() AT TIME ZONE 'utc')";
  // url, title, minutes ago or a date, source, tags, read, archived,
  // deleted, customAttributes.
  final rows = [
    "('https://find-check.example/1', 'Findcheck alpha', $now - interval '1 minute', 'manual', '[\"fc-one\"]', false, false, false, "
        "'{\"atode\":{\"note\":\"A note about an osprey\"}}')",
    "('https://find-check.example/2', 'Findcheck bravo', $now - interval '2 minutes', 'chromeExtension', '[]', true, false, false, "
        "'{\"goodlinks\":{\"fields\":{\"author\":\"Findcheck Author\"},\"highlights\":[{\"id\":\"h1\",\"content\":\"A heron waits\"}]}}')",
    "('https://find-check.example/3', 'Findcheck charlie', $now - interval '3 minutes', 'goodLinks', '[]', true, true, false, "
        "'{\"goodlinks\":{\"fields\":{\"author\":\"Findcheck Author\"},\"highlights\":[{\"id\":\"h2\"}]}}')",
    "('https://find-check.example/4', 'Findcheck delta', timestamp '2020-06-01 12:00', 'goodLinks', '[]', false, false, false, '{}')",
    "('https://find-check.example/5', 'Findcheck kestrel', $now - interval '5 minutes', 'manual', '[]', false, false, true, '{}')",
  ];
  const article = '# Findcheck delta\n\nA plover runs on the sand.';
  return '''
INSERT INTO link (id, url, "normalizedUrl", title, "savedAt", tags, favorite,
  "readAt", "archivedAt", source, "readChangedAt", "archivedChangedAt",
  "tagsChangedAt", "favoriteChangedAt", "attributesChangedAt", "deletedAt",
  "changeSeq", "accountId", "clientId", "customAttributes")
SELECT n, url, url, title, saved, tags::json, false,
  CASE WHEN r THEN saved END, CASE WHEN a THEN saved END, source,
  saved, saved, saved, saved, saved, CASE WHEN d THEN saved END,
  n, '$account', '$client', attributes::jsonb
FROM (SELECT nextval('link_id_seq') AS n, v.*
      FROM (VALUES
        ${rows.join(',\n        ')}
      ) AS v (url, title, saved, source, tags, r, a, d, attributes)) AS s;
INSERT INTO article ("linkId", markdown, source, sha256, bytes, "updatedAt")
SELECT id, m, 'goodlinks', encode(sha256(convert_to(m, 'UTF8')), 'hex'),
  octet_length(m), "savedAt"
FROM (SELECT id, "savedAt", '$article' AS m FROM link
      WHERE "accountId" = '$account'
        AND url = 'https://find-check.example/4') AS l;
''';
}

/// The `link.find` call: one page of [limit] links after [cursor].
typedef FindPage = Future<LinkFindPage> Function(
  LinkQuery query,
  int limit,
  String? cursor,
);

/// Runs each check and [pagingCheck] with [find], and gives [say] one line
/// for each: PASS or FAIL, the time, and the counts. No line holds a title,
/// URL, tag, or error message. Returns the number of failed checks.
Future<int> runChecks(FindPage find, void Function(String) say) async {
  var failed = 0;
  for (final check in checks) {
    try {
      final watch = Stopwatch()..start();
      final page = await find(check.query, 50, null);
      final ms = watch.elapsedMilliseconds;
      final count = page.links.length;
      if (count == check.count && page.cursor == null) {
        say('PASS ${check.name}: $count links in $ms ms');
      } else {
        failed++;
        say(
          'FAIL ${check.name}: $count links, expected ${check.count}'
          '${page.cursor == null ? '' : ', and more pages'}',
        );
      }
    } on Object catch (error) {
      failed++;
      say('FAIL ${check.name}: the call failed (${error.runtimeType})');
    }
  }
  try {
    final whole = await find(pagingCheck.query, 50, null);
    final paged = <String>[];
    String? cursor;
    var pages = 0;
    do {
      final page = await find(pagingCheck.query, 1, cursor);
      paged.addAll(page.links.map((link) => link.normalizedUrl));
      cursor = page.cursor;
      pages++;
    } while (cursor != null && pages <= pagingCheck.count);
    final same =
        paged.length == pagingCheck.count &&
        paged.join('\n') ==
            whole.links.map((link) => link.normalizedUrl).join('\n');
    if (same) {
      say('PASS ${pagingCheck.name}: ${paged.length} links in $pages pages');
    } else {
      failed++;
      say(
        'FAIL ${pagingCheck.name}: ${paged.length} links in $pages pages, '
        'expected ${pagingCheck.count} in the order of one page',
      );
    }
  } on Object catch (error) {
    failed++;
    say('FAIL ${pagingCheck.name}: the call failed (${error.runtimeType})');
  }
  return failed;
}

Future<void> main(List<String> arguments) async {
  switch (arguments) {
    case ['seed-sql', final account, final client]:
      stdout.write(seedSql(account, client));
    case ['check', final url]:
      final environment = Platform.environment;
      if ((environment['ATODE_HOME'] ?? '').isEmpty ||
          (environment['ATODE_TOKEN'] ?? '').isEmpty) {
        stderr.writeln('Set ATODE_HOME to a scratch folder and ATODE_TOKEN.');
        exit(64);
      }
      final service = openProfileService('find-check', build: 'find-check');
      await service.settings.setServerUrl(url);
      final failed = await runChecks(
        (query, limit, cursor) =>
            service.findLinks(query, limit: limit, cursor: cursor),
        stdout.writeln,
      );
      exit(failed == 0 ? 0 : 1);
    default:
      stderr.writeln(
        'Usage: find_check.dart seed-sql <account> <client>\n'
        '       find_check.dart check <server URL>',
      );
      exit(64);
  }
}
