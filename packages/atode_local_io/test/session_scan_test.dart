// The search of a tag in the local copy (GH-126): in the lines of the
// bucket files, and in a store in memory.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_local_io/atode_local_io.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 22, 12);

const tags = [
  'dart',
  'session:Work',
  'session:Work 2',
  'session:Café "x"',
  r'session:back\slash]',
  'session:日本語',
  'not session:Work',
  'SESSION:Work',
];

Link randomLink(int i, Random random) {
  var link =
      Link.capture(
        url: 'https://example.com/$i?q=session:Work',
        title: i.isEven ? 'session:Work' : 'Title "$i"',
        savedAt: noon.add(Duration(seconds: i ~/ 3)),
        source: LinkSource.manual,
      ).copyWith(
        tags: [
          for (final tag in tags)
            if (random.nextInt(4) == 0) tag,
        ],
        customAttributes: {
          'other': {
            'tags': ['session:Work'],
          },
        },
      );
  if (i % 5 == 0) link = link.archive(noon);
  return link;
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('atode-tags-'));
  tearDown(() => folder.deleteSync(recursive: true));

  KeyedLinkStore bucketStore() => KeyedLinkStore(
    BucketFileStorageArea(folder.path, bucketPrefix: KeyedLinkStore.keyPrefix),
  );

  for (final (name, open) in [
    ('the bucket files', bucketStore),
    ('memory', () => KeyedLinkStore(FakeStorageArea())),
  ]) {
    test('GH126-AC1: $name give the links that have the tag', () async {
      final random = Random(126);
      final links = [for (var i = 0; i < 400; i++) randomLink(i, random)];
      final store = open();
      await store.writeAll(put: links);

      for (final tag in tags) {
        final found = await store.tagged(tag);
        final want = links.where((link) => link.tags.contains(tag)).toList()
          ..sort((a, b) {
            final byTime = b.savedAt.compareTo(a.savedAt);
            return byTime != 0
                ? byTime
                : a.normalizedUrl.compareTo(b.normalizedUrl);
          });
        expect(await found.read(0, found.length), want, reason: tag);
      }
      final live = await store.tagged('dart', view: LinkView.live);
      expect(
        live.length,
        links.where((l) => l.tags.contains('dart') && !l.isArchived).length,
      );
      expect(
        [for (final s in await store.sessions()) (s.tag, s.links, s.savedAt)],
        [for (final s in sessionsOf(links)) (s.tag, s.links, s.savedAt)],
      );
    });
  }
}
