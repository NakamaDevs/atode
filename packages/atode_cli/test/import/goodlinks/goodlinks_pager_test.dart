import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_pager.dart';
import 'package:test/test.dart';

import 'synthetic_library.dart';

/// Reads [library] to its end, and returns the IDs in the order read and
/// the warnings.
Future<({List<String> ids, List<String> warnings, int steps})> readAll(
  SyntheticLibrary library, {
  int pageSize = 250,
  ImportCursor from = ImportCursor.start,
}) async {
  final pager = GoodLinksPager(
    GoodLinksCli(library.run, delay: (_) async {}),
    pageSize: pageSize,
  );
  final ids = <String>[];
  final warnings = <String>[];
  var cursor = from;
  var steps = 0;
  while (true) {
    final step = await pager.next(
      cursor,
      (links) async => ids.addAll(links.map((link) => link.id)),
    );
    steps++;
    if (step.warning != null) warnings.add(step.warning!);
    cursor = step.cursor;
    if (!step.hasMore) break;
    expect(steps, lessThan(10000), reason: 'the pager does not end');
  }
  return (ids: ids, warnings: warnings, steps: steps);
}

GoodLinksLink at(String id, int seconds) => GoodLinksLink(
  id: id,
  url: 'https://example.com/$id',
  addedAt: DateTime.utc(2012).add(Duration(seconds: seconds)),
);

void main() {
  test('GH39-AC3: pages by date, with no offset, and reads each link one '
      'time', () async {
    final library = SyntheticLibrary.generate(count: 1000);
    final result = await readAll(library);
    expect(result.ids, [for (final link in library.links) link.id]);
    expect(library.requests.first, [
      'link',
      'search',
      '--sort',
      'oldest-saved',
      '--limit',
      '250',
    ]);
    // Link 249 is the last of the first page. It was saved at minute 249.
    expect(library.requests[1], [
      'link',
      'search',
      '--sort',
      'oldest-saved',
      '--added-after',
      goodLinksTime(
        library.links[249].addedAt.subtract(const Duration(seconds: 1)),
      ),
      '--added-before',
      '2100-01-01T00:00:00Z',
      '--limit',
      '250',
    ]);
    for (final request in library.requests) {
      expect(request, isNot(contains('--offset')));
      expect(request.take(2), ['link', 'search']);
    }
    expect(result.warnings, isEmpty);
  });

  test('GH39-AC4: drops the links of the border second that it already '
      'read', () async {
    final library = SyntheticLibrary([
      at('a', 0),
      at('b', 1),
      at('c', 2),
      at('d1', 3),
      at('d2', 3),
      at('d3', 3),
      at('e', 4),
    ]);
    final result = await readAll(library, pageSize: 4);
    expect(result.ids, ['a', 'b', 'c', 'd1', 'd2', 'd3', 'e']);
  });

  test('GH39-AC5: stops after the page with hasMore false', () async {
    final library = SyntheticLibrary.generate(count: 300);
    final result = await readAll(library);
    expect(result.ids, hasLength(300));
    expect(library.requests, hasLength(2));
  });

  test('GH39-AC5: an empty library is one request and no link', () async {
    final library = SyntheticLibrary([]);
    final result = await readAll(library);
    expect(result.ids, isEmpty);
    expect(library.requests, hasLength(1));
  });

  test('GH39-AC7: reads a second with more links than a page with '
      'offsets, then goes on after it', () async {
    final library = SyntheticLibrary.generate(count: 1000, sameSecond: [600]);
    final result = await readAll(library);
    expect(result.ids.toSet(), {for (final link in library.links) link.id});
    expect(result.ids, hasLength(1000));

    final group = library.links
        .where(
          (link) =>
              library.links.where((o) => o.addedAt == link.addedAt).length > 1,
        )
        .first
        .addedAt;
    final before = goodLinksTime(group.add(const Duration(seconds: 1)));
    final after = goodLinksTime(group.subtract(const Duration(seconds: 1)));
    final second = library.requests
        .where((request) => request.contains(before))
        .toList();
    expect(second, [
      for (final offset in [0, 250, 500])
        [
          'link',
          'search',
          '--sort',
          'oldest-saved',
          '--added-after',
          after,
          '--added-before',
          before,
          '--limit',
          '250',
          '--offset',
          '$offset',
        ],
    ]);
    // The request after the second asks for links after T, with no offset.
    final next = library.requests[library.requests.indexOf(second.last) + 1];
    expect(next, [
      'link',
      'search',
      '--sort',
      'oldest-saved',
      '--added-after',
      goodLinksTime(group),
      '--added-before',
      '2100-01-01T00:00:00Z',
      '--limit',
      '250',
    ]);
    expect(result.warnings, isEmpty);
  });

  test('GH39-AC7: a page border inside a large second needs no special '
      'case', () async {
    // 100 links, then 600 in one second: the first page ends inside it.
    final library = SyntheticLibrary([
      for (var i = 0; i < 100; i++) at('a$i', i),
      for (var i = 0; i < 600; i++) at('s$i', 1000),
      for (var i = 0; i < 100; i++) at('z$i', 2000 + i),
    ]);
    final result = await readAll(library);
    expect(result.ids, hasLength(800));
    expect(result.ids.toSet(), hasLength(800));
  });

  test('ends, and gives each link one time, when goodlinks gives a second '
      'again after a request for later links', () async {
    // A goodlinks whose --added-after is not strict.
    final library = SyntheticLibrary([
      for (var i = 0; i < 600; i++) at('s$i', 1000),
    ]);
    final loose = GoodLinksPager(
      GoodLinksCli((arguments, timeout) async {
        final i = arguments.indexOf('--added-after');
        if (i >= 0 && !arguments.contains('--added-before')) {
          final after = DateTime.parse(arguments[i + 1]);
          arguments = [...arguments]
            ..[i + 1] = goodLinksTime(
              after.subtract(const Duration(seconds: 1)),
            );
        }
        return library.answer(arguments);
      }, delay: (_) async {}),
      pageSize: 250,
    );
    var cursor = ImportCursor.start;
    final ids = <String>[];
    for (var steps = 0; ; steps++) {
      expect(steps, lessThan(50), reason: 'the pager does not end');
      final step = await loose.next(
        cursor,
        (links) async => ids.addAll(links.map((link) => link.id)),
      );
      cursor = step.cursor;
      if (!step.hasMore) break;
    }
    // It skips the links of the second again, and gives each link once.
    expect(ids.toSet(), hasLength(library.links.length));
    expect(ids, hasLength(library.links.length));
  });

  test('stops, and does not loop, when --offset changes nothing', () async {
    final library = SyntheticLibrary([
      for (var i = 0; i < 600; i++) at('s$i', 1000),
    ]);
    final pager = GoodLinksPager(
      GoodLinksCli((arguments, timeout) async {
        final i = arguments.indexOf('--offset');
        return library.answer(
          i < 0 ? arguments : ([...arguments]..[i + 1] = '0'),
        );
      }, delay: (_) async {}),
      pageSize: 250,
    );
    await expectLater(
      pager.next(ImportCursor.start, (_) async {}),
      throwsA(isA<GoodLinksException>()),
    );
    expect(library.requests.length, lessThan(5));
  });

  test('GH39-AC9: when a pass gives an ID two times, it reads the second '
      'again and gives each link one time', () async {
    final library = SyntheticLibrary.generate(count: 1000, sameSecond: [600]);
    // The first page of the library, the page that finds the second, and
    // then the three requests of the first pass, which come shuffled.
    final plain = await readAll(
      SyntheticLibrary.generate(count: 1000, sameSecond: [600]),
    );
    library.requests.clear();
    var requests = 0;
    final pager = GoodLinksPager(
      GoodLinksCli((arguments, timeout) async {
        requests++;
        if (arguments.contains('--added-before') &&
            library.unstableNext == 0 &&
            requests < 6) {
          library.unstableNext = 1;
        }
        return library.answer(arguments);
      }, delay: (_) async {}),
      pageSize: 250,
    );
    final ids = <String>[];
    final warnings = <String>[];
    var cursor = ImportCursor.start;
    while (true) {
      final step = await pager.next(
        cursor,
        (links) async => ids.addAll(links.map((link) => link.id)),
      );
      if (step.warning != null) warnings.add(step.warning!);
      cursor = step.cursor;
      if (!step.hasMore) break;
    }
    expect(ids, hasLength(1000));
    expect(ids.toSet(), plain.ids.toSet());
    expect(warnings, isEmpty);
    final passes = library.requests.where(
      (r) => r.contains('--offset') && r.last == '0',
    );
    expect(passes.length, inInclusiveRange(2, 3));
  });

  test('GH39-AC9: after 3 passes with a repeat, it goes on and warns with '
      'the second and the count', () async {
    final library = SyntheticLibrary.generate(count: 1000, sameSecond: [600]);
    final pager = GoodLinksPager(
      GoodLinksCli((arguments, timeout) async {
        if (arguments.contains('--added-before')) library.unstableNext = 1;
        return library.answer(arguments);
      }, delay: (_) async {}),
      pageSize: 250,
    );
    final ids = <String>[];
    final warnings = <String>[];
    var cursor = ImportCursor.start;
    while (true) {
      final step = await pager.next(
        cursor,
        (links) async => ids.addAll(links.map((link) => link.id)),
      );
      if (step.warning != null) warnings.add(step.warning!);
      cursor = step.cursor;
      if (!step.hasMore) break;
    }
    expect(ids.toSet(), hasLength(ids.length), reason: 'a link came two times');
    final passes = library.requests.where(
      (r) => r.contains('--offset') && r.last == '0',
    );
    expect(passes, hasLength(3));
    expect(warnings, hasLength(1));
    expect(warnings.single, contains('2012-'));
    expect(warnings.single, contains('different links'));
    expect(warnings.single, isNot(contains('example')));
  });

  group('GoodLinks keeps fractions of a second', () {
    test('GH39-AC7, GH39-AC8: two full seconds next to each other are each '
        'read one time', () async {
      // As in the owner's library: 711 links in one second, 705 in the
      // next, with links before and after.
      final library = SyntheticLibrary([
        for (var i = 0; i < 300; i++) at('a$i', i * 60),
        for (var i = 0; i < 711; i++) at('b$i', 20000),
        for (var i = 0; i < 705; i++) at('c$i', 20001),
        for (var i = 0; i < 300; i++) at('d$i', 30000 + i * 60),
      ], fractional: true);
      final read = await readAll(library);
      expect(read.ids, hasLength(2016));
      expect(read.ids.toSet(), hasLength(2016));
    });

    test('GH39-AC3: a library with fractions is read with each link one '
        'time', () async {
      final library = SyntheticLibrary.generate(
        count: 3000,
        sameSecond: [300, 600],
        fractional: true,
      );
      final read = await readAll(library);
      expect(read.ids.toSet(), hasLength(3000));
      expect(read.ids, hasLength(3000));
    });

    test('GH39-AC3: links one second apart, more than a page, are each read '
        'one time', () async {
      final library = SyntheticLibrary([
        for (var i = 0; i < 900; i++) at('e$i', i ~/ 3),
      ], fractional: true);
      final read = await readAll(library);
      expect(read.ids.toSet(), hasLength(900));
      expect(read.ids, hasLength(900));
    });
  });

  test('GH39-AC7: the default page of 1,000 reads a second of 711 links in '
      'one request, with no --offset', () async {
    // GoodLinks gives links with one time in an order that is not stable,
    // so an --offset inside such a second can miss links. On the owner's
    // library, pages of 250 missed 945 of 142,025 links; pages of 1,000
    // missed none (2026-12-15).
    final library = SyntheticLibrary([
      for (var i = 0; i < 300; i++) at('a$i', i * 60),
      for (var i = 0; i < 711; i++) at('b$i', 20000),
      for (var i = 0; i < 300; i++) at('d$i', 30000 + i * 60),
    ], fractional: true);
    final pager = GoodLinksPager(
      GoodLinksCli(library.run, delay: (_) async {}),
    );
    expect(pager.pageSize, 1000);
    final ids = <String>[];
    var cursor = ImportCursor.start;
    while (true) {
      final step = await pager.next(
        cursor,
        (links) async => ids.addAll(links.map((link) => link.id)),
      );
      cursor = step.cursor;
      if (!step.hasMore) break;
    }
    expect(ids.toSet(), hasLength(1311));
    expect(ids, hasLength(1311));
    expect(library.requests.where((r) => r.contains('--offset')), isEmpty);
  });

  test('GH41-AC50: reads the links that GoodLinks leaves out of a request '
      'with --added-after alone', () async {
    // As in the owner's library: one bulk save put thousands of links in
    // a few seconds, and `--added-after` with no `--added-before` left
    // those seconds out.
    final library = SyntheticLibrary([
      for (var i = 0; i < 300; i++) at('a$i', 19700 + i),
      for (var s = 0; s < 4; s++)
        for (var i = 0; i < 30; i++) at('b$s-$i', 20000 + s),
      for (var i = 0; i < 300; i++) at('c$i', 20010 + i * 60),
    ], fractional: true);
    library.afterOnlyHides.addAll([
      for (var s = 0; s < 4; s++)
        DateTime.utc(2012).add(Duration(seconds: 20000 + s)),
    ]);
    final read = await readAll(library);
    expect(read.ids.toSet(), hasLength(720));
    expect(read.ids, hasLength(720));
    for (final request in library.linkRequests) {
      if (request.contains('--added-after')) {
        expect(request, contains('--added-before'));
      }
    }
  });
}
