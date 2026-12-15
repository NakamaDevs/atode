/// The fake `goodlinks` executable for the integration and E2E tests of
/// the GoodLinks import (GH-39). It serves only a synthetic library, which
/// it makes from its environment:
///
/// - `FAKE_GOODLINKS_COUNT`: the number of links (default 1,000).
/// - `FAKE_GOODLINKS_SAME_SECOND`: group sizes, such as `300` or `600,300`.
/// - `FAKE_GOODLINKS_NOT_HTTP`, `_READ`, `_STARRED`, `_TAGGED`,
///   `_DUPLICATES`: how many links have that property.
/// - `FAKE_GOODLINKS_MARKER`: a word in each URL, title, and tag.
/// - `FAKE_GOODLINKS_SLOW_MS`: a wait before each answer.
/// - `FAKE_GOODLINKS_LOG`: a file that gets one line for each request.
///
/// - `FAKE_GOODLINKS_HIGHLIGHTS`: the number of highlights.
/// - `FAKE_GOODLINKS_ARTICLES`: the number of links with cached article
///   text, and `FAKE_GOODLINKS_LARGE_ARTICLES`: how many of those have
///   1 MiB and 1 byte (GH-41 step 3).
///
/// It exits with an error on any subcommand other than `link search`,
/// `highlight search`, and
/// `link content <id> --format markdown --auto-download false`.
library;

import 'dart:io';

import 'synthetic_library.dart';

Future<void> main(List<String> arguments) async {
  final env = Platform.environment;
  int number(String name, [int fallback = 0]) =>
      int.parse(env['FAKE_GOODLINKS_$name'] ?? '$fallback');
  final log = env['FAKE_GOODLINKS_LOG'];
  if (log != null) {
    File(log).writeAsStringSync(
      '${arguments.join(' ')}\n',
      mode: FileMode.append,
      flush: true,
    );
  }
  final library = SyntheticLibrary.generate(
    count: number('COUNT', 1000),
    sameSecond: [
      for (final size in (env['FAKE_GOODLINKS_SAME_SECOND'] ?? '').split(','))
        if (size.isNotEmpty) int.parse(size),
    ],
    notHttp: number('NOT_HTTP'),
    read: number('READ'),
    starred: number('STARRED'),
    tagged: number('TAGGED'),
    duplicates: number('DUPLICATES'),
    highlights: number('HIGHLIGHTS'),
    articles: number('ARTICLES'),
    largeArticles: number('LARGE_ARTICLES'),
    marker: env['FAKE_GOODLINKS_MARKER'] ?? 'synthetic',
  );
  final slow = number('SLOW_MS');
  if (slow > 0) await Future<void>.delayed(Duration(milliseconds: slow));
  final output = library.answer(arguments);
  stdout.write(output.stdout);
  stderr.write(output.stderr);
  await stdout.flush();
  await stderr.flush();
  exit(output.exitCode);
}
