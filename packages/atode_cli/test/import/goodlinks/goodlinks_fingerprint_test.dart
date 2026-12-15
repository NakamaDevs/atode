import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_fingerprint.dart';
import 'package:test/test.dart';

import 'synthetic_library.dart';

void main() {
  Future<Map<String, Object>> fingerprintOf(SyntheticLibrary library) =>
      fingerprintGoodLinks(GoodLinksCli(library.run, delay: (_) async {}));

  test('GH41-AC25: the fingerprint gives counts and hashes only, with '
      'read-only commands', () async {
    final library = SyntheticLibrary.generate(
      count: 1200,
      sameSecond: [300],
      highlights: 7,
      marker: 'private-marker',
    );
    final result = await fingerprintOf(library);
    expect(result['links'], 1200);
    expect(result['highlights'], 7);
    expect(result.keys, {
      'links',
      'linksSha256',
      'highlights',
      'highlightsSha256',
    });
    expect('$result', isNot(contains('private-marker')));
    expect('$result', isNot(contains('http')));
    for (final request in library.requests) {
      expect(
        request.take(2).toList(),
        anyOf(equals(['link', 'search']), equals(['highlight', 'search'])),
      );
    }
    // Pages go by saved time, not by a deep offset.
    final offsets = [
      for (final request in library.linkRequests)
        if (request.contains('--offset'))
          int.parse(request[request.indexOf('--offset') + 1]),
    ];
    expect(offsets.every((offset) => offset < 1000), isTrue);
  });

  test('GH41-AC25: equal libraries give equal fingerprints; a change gives '
      'another', () async {
    final a = await fingerprintOf(SyntheticLibrary.generate(count: 50));
    final b = await fingerprintOf(SyntheticLibrary.generate(count: 50));
    expect(a, b);
    final library = SyntheticLibrary.generate(count: 50);
    final changed = SyntheticLibrary([
      ...library.links.take(49),
      GoodLinksLink(
        id: library.links.last.id,
        url: library.links.last.url,
        addedAt: library.links.last.addedAt,
        starred: !library.links.last.starred,
      ),
    ]);
    final c = await fingerprintOf(changed);
    expect(c['links'], 50);
    expect(c['linksSha256'], isNot(a['linksSha256']));
  });
}
