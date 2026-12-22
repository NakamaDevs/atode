// The search in the lines of the bucket files, with no decode of a link
// (GH-95).
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 21, 12);

/// "K" is the Kelvin sign: its lowercase letter is the ASCII "k".
const pieces = [
  'Dart',
  'dart:io',
  'CAFÉ',
  'cafe',
  'Straße',
  '日本語',
  '"quoted"',
  r'back\slash', //
  'tab\there',
  'line\nbreak',
  '\u212Aelvin',
  'İstanbul',
  '😀',
  'url',
  'title',
  'a',
];

Link randomLink(int i, Random random) {
  String piece() => pieces[random.nextInt(pieces.length)];
  var link = Link.capture(
    url:
        'https://example.com/${Uri.encodeComponent(piece())}/$i'
        '?q=${i.isEven ? piece().replaceAll(RegExp(r'\s'), '') : i}',
    title: '${piece()} ${piece()} $i',
    savedAt: noon.add(Duration(seconds: i ~/ 3)),
    source: LinkSource.manual,
  );
  if (i % 5 == 0) link = link.archive(noon);
  if (i % 2 == 0) link = link.markRead(noon);
  if (i % 3 == 0) {
    link = link.copyWith(
      tags: ['onlytag'],
      customAttributes: {
        'title': {'title': 'onlyattribute', 'url': 'onlyattribute'},
      },
    );
  }
  return link;
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('atode-scan-'));
  tearDown(() => folder.deleteSync(recursive: true));

  BucketFileStorageArea area() => BucketFileStorageArea(
    folder.path,
    bucketPrefix: KeyedLinkStore.keyPrefix,
  );

  Future<List<Link?>> search(
    KeyedLinkStore store,
    LinkView view,
    LinkMatch match,
  ) async {
    final found = await store.matching(view, match);
    return found.read(0, found.length);
  }

  test('GH95-AC2: the scan finds the links that the full text has', () async {
    final random = Random(95);
    final store = KeyedLinkStore(area());
    await store.writeAll(
      put: [for (var i = 0; i < 1500; i++) randomLink(i, random)],
    );
    final every = await KeyedLinkStore(area()).list(includeArchived: true);
    for (final query in [
      for (final piece in pieces) ...[piece, piece.toUpperCase()],
      'dart cafe', 'k', 'kelvin', 'é', 'example.com/ 14', 'nothing-has-this', //
      'onlytag', 'onlyattribute', 'https', 'normalizedurl', 'savedat', r'\n',
    ]) {
      final words = query.toLowerCase().split(RegExp(r'\s+'))..remove('');
      for (final view in LinkView.values) {
        expect(await search(store, view, WordsMatch(words)), [
          for (final link in every)
            if (view.has(isRead: link.isRead, isArchived: link.isArchived) &&
                words.every(
                  '${link.title}\n${link.url}'.toLowerCase().contains,
                ))
              link,
        ], reason: '"$query" in ${view.name}');
      }
    }
    expect(
      await search(store, LinkView.all, const WordsMatch(['onlyattribute'])),
      isEmpty,
    );
  });

  test('GH95-AC4: a key match gets each normalized url', () async {
    final random = Random(4);
    final store = KeyedLinkStore(area());
    final links = [for (var i = 0; i < 300; i++) randomLink(i, random)];
    await store.writeAll(put: links);
    for (final link in links.take(40)) {
      expect(
        await search(
          store,
          LinkView.all,
          UrlMatch((url) => url == link.normalizedUrl),
        ),
        [link],
      );
    }
  });

  test('GH95-AC3: a search sees the write of another program', () async {
    final random = Random(3);
    final links = [for (var i = 0; i < 600; i++) randomLink(i, random)];
    final store = KeyedLinkStore(area());
    await store.writeAll(put: links);
    final before = await store.snapshot(LinkView.all);
    // Another program changes each title until every file is small again.
    final other = KeyedLinkStore(area());
    for (var round = 0; round < 70; round++) {
      await other.writeAll(
        put: [for (final link in links) link.copyWith(title: 'Round $round')],
      );
    }
    await other.writeAll(remove: [links.first.normalizedUrl]);
    expect(
      await search(store, LinkView.all, const WordsMatch(['round', '69'])),
      hasLength(greaterThanOrEqualTo(599)),
    );
    // The snapshot of before has old places. It finds the moved lines.
    final old = await before.matching(const WordsMatch(['round']));
    final found = await old.read(0, old.length);
    // A line of before can still be at its place, so the title can be of an
    // older round. The link is always the right one, and the removed one is
    // not there.
    expect(found.nonNulls.map((link) => link.normalizedUrl).toSet(), {
      for (final link in links.skip(1)) link.normalizedUrl,
    });
  });

  test('GH95-AC2: a line of another form is decoded in full', () async {
    final link = Link.capture(
      url: 'https://example.com/other-form',
      title: 'Needle',
      savedAt: noon,
      source: LinkSource.manual,
    );
    final key = '${KeyedLinkStore.keyPrefix}${link.normalizedUrl}';
    final json = link.toJson();
    final bucket = BucketFileStorageArea.bucketOf(key);
    final name = 'bucket-${bucket.toRadixString(16).padLeft(2, '0')}.jsonl';
    for (final line in [
      '["$key", ${const JsonEncoder.withIndent(null).convert(json)}]',
      '["$key",${jsonEncode(json).replaceAll('":', '" : ')}]',
      jsonEncode([key, Map.fromEntries(json.entries.toList().reversed)]),
      jsonEncode([key, json]).replaceAll('Needle', r'\u004eeedle'),
    ]) {
      File('${folder.path}/$name').writeAsStringSync('$line\n');
      expect(
        await search(
          KeyedLinkStore(area()),
          LinkView.all,
          const WordsMatch(['needle']),
        ),
        [link],
        reason: line,
      );
    }
  });

  test('GH95-AC2: a page of a search is the newest links', () async {
    final store = KeyedLinkStore(area());
    await store.writeAll(
      put: [
        for (var i = 0; i < 1000; i++)
          Link.capture(
            url: 'https://example.com/$i',
            title: 'Same words',
            savedAt: noon.add(Duration(seconds: i)),
            source: LinkSource.manual,
          ),
      ],
    );
    final found = await store.matching(
      LinkView.live,
      const WordsMatch(['same']),
    );
    expect(found.length, 1000);
    final page = await found.read(0, 5);
    expect(page.map((link) => link!.url), [
      for (var i = 999; i > 994; i--) 'https://example.com/$i',
    ]);
  });
}
