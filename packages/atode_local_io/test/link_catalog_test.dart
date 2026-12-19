// The paged link store on bucket files (GH-108).
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 15, 12);

/// Three links in a row have one saved time.
Link link(int i, {String? title}) {
  var link = Link.capture(
    url: 'https://example.com/${(i * 7919) % 100003}/$i',
    title: title ?? 'Link $i',
    savedAt: noon.add(Duration(seconds: i ~/ 3)),
    source: LinkSource.manual,
  );
  if (i % 5 == 0) link = link.archive(noon);
  if (i % 2 == 0) link = link.markRead(noon);
  return link;
}

void main() {
  late Directory folder;
  late File indexFile;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('atode-catalog-');
    indexFile = File('${folder.path}/links.index');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  BucketFileStorageArea area() => BucketFileStorageArea(
    folder.path,
    bucketPrefix: KeyedLinkStore.keyPrefix,
  );

  Future<List<Link?>> all(LinkSnapshot snapshot, {int page = 37}) async => [
    for (var start = 0; start < snapshot.length; start += page)
      ...await snapshot.read(start, page),
  ];

  /// Each view of [store] has the links and the order of `list` in a new
  /// store, which reads every file.
  Future<void> expectSameAsList(KeyedLinkStore store) async {
    final every = await KeyedLinkStore(area()).list(includeArchived: true);
    for (final view in LinkView.values) {
      expect(await all(await store.snapshot(view)), [
        for (final link in every)
          if (view.has(isRead: link.isRead, isArchived: link.isArchived)) link,
      ], reason: view.name);
    }
  }

  test(
    'GH108-AC2: the pages give the links and the order of the list',
    () async {
      final store = KeyedLinkStore(area());
      expect((await store.snapshot(LinkView.live)).length, 0);
      await store.writeAll(put: [for (var i = 0; i < 1000; i++) link(i)]);
      await expectSameAsList(store);
      final snapshot = await store.snapshot(LinkView.live);
      expect(await snapshot.read(snapshot.length, 10), isEmpty);
      expect(await snapshot.read(snapshot.length + 5, 10), isEmpty);
    },
  );

  test('GH108-AC2: the order stays right after random changes', () async {
    final random = Random(108);
    final store = KeyedLinkStore(area());
    await store.writeAll(put: [for (var i = 0; i < 400; i++) link(i)]);
    for (var round = 0; round < 12; round++) {
      await store.writeAll(
        put: [
          for (var n = 0; n < 60; n++)
            link(random.nextInt(600), title: 'Round $round'),
        ],
        remove: [
          for (var n = 0; n < 20; n++) link(random.nextInt(600)).normalizedUrl,
        ],
      );
      await expectSameAsList(store);
    }
  });

  test('GH108-AC3: a snapshot does not change', () async {
    final store = KeyedLinkStore(area());
    await store.writeAll(put: [for (var i = 0; i < 300; i++) link(i)]);
    final before = await store.snapshot(LinkView.unread);
    final links = await all(before);
    await store.writeAll(put: [for (var i = 300; i < 400; i++) link(i)]);
    await store.update(links[3]!.markRead(noon));
    expect(await all(before), links);
    final after = await store.snapshot(LinkView.unread);
    expect(after.length, isNot(before.length));
    await expectSameAsList(store);
  });

  test('GH108-AC4: a start reads only the new lines', () async {
    await KeyedLinkStore(area())
        .writeAll(put: [for (var i = 0; i < 2000; i++) link(i)]);
    await KeyedLinkStore(area()).snapshot(LinkView.live);
    expect(indexFile.existsSync(), isTrue);

    final unchanged = area();
    await KeyedLinkStore(unchanged).snapshot(LinkView.live);
    expect(unchanged.lastScannedBytes, 0);

    await KeyedLinkStore(area()).save(link(5001));
    final started = area();
    final store = KeyedLinkStore(started);
    final snapshot = await store.snapshot(LinkView.live);
    expect(started.lastScannedBytes, inInclusiveRange(1, 1000));
    expect((await snapshot.read(0, 1)).single, link(5001));
    await expectSameAsList(store);
  });

  test(
    'GH108-AC5: a missing, short, changed, or old index is made again',
    () async {
      await KeyedLinkStore(area())
          .writeAll(put: [for (var i = 0; i < 500; i++) link(i)]);
      await KeyedLinkStore(area()).snapshot(LinkView.live);
      final good = indexFile.readAsBytesSync();
      final damaged = <List<int>?>[
        null,
        const [],
        good.sublist(0, good.length ~/ 2),
        [...good]..[good.length - 9] ^= 1,
        [...good]..[0] ^= 1,
      ];
      for (final bytes in damaged) {
        bytes == null
            ? indexFile.deleteSync()
            : indexFile.writeAsBytesSync(bytes);
        await expectSameAsList(KeyedLinkStore(area()));
        expect(indexFile.readAsBytesSync(), good);
      }
    },
  );

  test(
    'GH108-AC6: a bucket file that got small again gives the right links',
    () async {
      final store = KeyedLinkStore(area());
      await store.writeAll(put: [for (var i = 0; i < 600; i++) link(i)]);
      for (var round = 0; round < 3; round++) {
        await store.writeAll(
          put: [for (var i = 0; i < 600; i++) link(i, title: 'Round $round')],
        );
      }
      final snapshot = await store.snapshot(LinkView.live);
      final links = await all(snapshot);
      // Another program writes each file again, with one line for each key
      // and the other order.
      for (final file in folder.listSync().whereType<File>()) {
        if (!file.path.endsWith('.jsonl')) continue;
        final last = <Object?, String>{
          for (final line in file.readAsLinesSync())
            (jsonDecode(line) as List).first: line,
        };
        file.writeAsStringSync(
          last.values.toList().reversed.map((line) => '$line\n').join(),
        );
      }
      expect(await all(snapshot), links);
      await expectSameAsList(store);
    },
  );

  test('GH108-AC11: the index of a place, and of one that is gone', () async {
    final store = KeyedLinkStore(area());
    await store.writeAll(put: [for (var i = 0; i < 300; i++) link(i)]);
    final snapshot = await store.snapshot(LinkView.live);
    final links = await all(snapshot);
    LinkPlace place(Link link) =>
        (savedAt: link.savedAt, normalizedUrl: link.normalizedUrl);
    for (var i = 0; i < links.length; i++) {
      expect(await snapshot.indexOf(place(links[i]!)), i);
      expect(
        await MemoryLinkSnapshot(links.cast()).indexOf(place(links[i]!)),
        i,
      );
    }
    await store.delete(links[10]!.normalizedUrl);
    final after = await store.snapshot(LinkView.live);
    final index = await after.indexOf(place(links[10]!));
    expect(index, 10);
    expect((await after.read(index, 1)).single, links[11]);
    expect(
      await after.indexOf((savedAt: DateTime.utc(2000), normalizedUrl: 'x')),
      after.length,
    );
  });

  test('a line that is not a link, or not complete, is in no view', () async {
    final store = KeyedLinkStore(area());
    await store.writeAll(put: [link(1), link(3)]);
    final other = area();
    await other.set('${KeyedLinkStore.keyPrefix}https://bad.example/', {
      'a': 1,
    });
    final file = folder.listSync().whereType<File>().firstWhere(
      (file) => file.path.endsWith('.jsonl'),
    );
    file.writeAsStringSync('["atode.link/part', mode: FileMode.append);
    await expectSameAsList(store);
    expect((await store.snapshot(LinkView.live)).length, 2);
  });

  test(
    'GH77-AC26: the index file goes through the private file hook',
    () async {
      final created = <String>[];
      final private = BucketFileStorageArea(
        folder.path,
        bucketPrefix: KeyedLinkStore.keyPrefix,
        fileCreated: created.add,
      );
      final store = KeyedLinkStore(private);
      await store.save(link(1));
      await store.snapshot(LinkView.live);
      expect(
        created.where((path) => path.contains('links.index')),
        hasLength(1),
      );
    },
  );

  group('GH108 Decision 12: a key is read from its own line', () {
    final prefix = KeyedLinkStore.keyPrefix;

    test(
      'random writes and removes by two areas give the last value',
      () async {
        final random = Random(12);
        final areas = [area(), area()];
        final model = <String, Object?>{};
        // Few keys in a small part of the buckets, so files get small again.
        final keys = [
          for (var i = 0; i < 40; i++) '${prefix}https://é"\\$i.example/\n',
        ];
        for (var round = 0; round < 400; round++) {
          final one = areas[random.nextInt(2)];
          final key = keys[random.nextInt(keys.length)];
          if (random.nextInt(4) == 0) {
            await one.remove(key);
            model.remove(key);
          } else {
            final value = {'round': round, 'text': 'ü' * random.nextInt(50)};
            await one.set(key, value);
            model[key] = value;
          }
          if (round % 10 == 0) {
            expect(await areas[random.nextInt(2)].getMany(keys), model);
          }
        }
        expect(await area().getMany(keys), model);
        expect(await area().getPrefixed(prefix), model);
      },
    );

    test('a cut line that looks complete does not hide the value', () async {
      final key = '${prefix}https://a.example/';
      await area().set(key, {'title': 'Good'});
      final file = folder.listSync().whereType<File>().single;
      file.writeAsStringSync(
        '["$key",{"title":"Cut","tags":[]',
        mode: FileMode.append,
      );
      final opened = area();
      expect(await opened.get(key), {'title': 'Good'});
      await opened.set(key, {'title': 'New'});
      expect(await opened.get(key), {'title': 'New'});
      expect(await area().get(key), {'title': 'New'});
    });
  });
}
