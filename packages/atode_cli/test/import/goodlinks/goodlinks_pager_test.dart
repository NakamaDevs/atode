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
        .where((request) => request.contains('--added-before'))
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

  test('stops, and does not loop, when goodlinks gives a second again '
      'after a request for later links', () async {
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
    );
    var cursor = ImportCursor.start;
    Future<void> readOn() async {
      for (var steps = 0; steps < 50; steps++) {
        final step = await loose.next(cursor, (_) async {});
        cursor = step.cursor;
        if (!step.hasMore) return;
      }
      fail('the pager does not end');
    }

    await expectLater(readOn(), throwsA(isA<GoodLinksException>()));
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
}
