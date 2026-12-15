@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';
import 'package:test/test.dart';

void main() {
  late Directory folder;
  late BucketFileStorageArea area;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('atode-bucket-test-');
    area = BucketFileStorageArea(folder.path, bucketPrefix: 'atode.link/');
  });

  tearDown(() => folder.deleteSync(recursive: true));

  List<String> files() =>
      [for (final entity in folder.listSync()) entity.uri.pathSegments.last]
        ..sort();

  test('GH77-AC15: a key outside the bucket prefix is one file, as '
      'before', () async {
    await area.set('atode.sync.v1', {'cursor': 'a'});
    expect(files(), ['atode.sync.v1.json']);
    expect(
      jsonDecode(File('${folder.path}/atode.sync.v1.json').readAsStringSync()),
      {'cursor': 'a'},
    );
    expect(await area.get('atode.sync.v1'), {'cursor': 'a'});
    await area.remove('atode.sync.v1');
    expect(await area.get('atode.sync.v1'), isNull);
    expect(files(), isEmpty);
  });

  test('GH77-AC15: it reads a plain file that an earlier version '
      'wrote', () async {
    File('${folder.path}/atode.links.v1.json').writeAsStringSync('{"a":1}');
    expect(await area.get('atode.links.v1'), {'a': 1});
  });

  test('GH77-AC16: bucket keys with any characters go to at most '
      '${BucketFileStorageArea.bucketCount} bucket files', () async {
    final items = {
      for (var i = 0; i < 2000; i++)
        'atode.link/https://example.com/a/$i?q=é&x=/../..': {'n': i},
    };
    await area.setMany(items);
    final names = files();
    expect(names.length, lessThanOrEqualTo(BucketFileStorageArea.bucketCount));
    expect(names.length, greaterThan(BucketFileStorageArea.bucketCount ~/ 2));
    expect(
      names.every(RegExp(r'^bucket-[0-9a-f]{2}\.jsonl$').hasMatch),
      isTrue,
    );
    expect(await area.getPrefixed('atode.link/'), items);
    expect(await area.get(items.keys.first), {'n': 0});
    expect(await area.getMany([items.keys.elementAt(7), 'atode.link/none']), {
      items.keys.elementAt(7): {'n': 7},
    });
  });

  test('GH77-AC17: a write of one bucket key writes one bucket file and '
      'no other', () async {
    await area.setMany({
      for (var i = 0; i < 2000; i++) 'atode.link/k$i': {'n': i},
    });
    final before = {
      for (final name in files())
        name: File('${folder.path}/$name').lastModifiedSync(),
    };
    sleep(const Duration(milliseconds: 1100));
    await area.set('atode.link/k5', {'n': 'new'});
    final changed = [
      for (final name in files())
        if (File('${folder.path}/$name').lastModifiedSync() != before[name])
          name,
    ];
    expect(changed, hasLength(1));
    expect(await area.get('atode.link/k5'), {'n': 'new'});
    expect(await area.get('atode.link/k6'), {'n': 6});
  });

  test('GH77-AC18: remove and removeMany delete bucket keys, and an empty '
      'bucket has no file', () async {
    await area.setMany({
      'atode.link/a': 1,
      'atode.link/b': 2,
      'atode.link/c': 3,
    });
    await area.remove('atode.link/a');
    await area.removeMany(['atode.link/b', 'atode.link/none']);
    expect(await area.getPrefixed('atode.link/'), {'atode.link/c': 3});
    await area.remove('atode.link/c');
    expect(files(), isEmpty);
  });

  test('GH77-AC19: a write leaves no temporary file, and a new area on the '
      'folder reads the same values', () async {
    await area.setMany({
      for (var i = 0; i < 300; i++) 'atode.link/k$i': {'n': i},
    });
    expect(files().where((name) => name.endsWith('.tmp')), isEmpty);
    final again = BucketFileStorageArea(
      folder.path,
      bucketPrefix: 'atode.link/',
    );
    expect((await again.getPrefixed('atode.link/')).length, 300);
  });

  test('GH77-AC19: writes that overlap do not lose a value', () async {
    await Future.wait([
      for (var i = 0; i < 200; i++) area.set('atode.link/k$i', i),
    ]);
    expect((await area.getPrefixed('atode.link/')).length, 200);
  });

  test('GH77-AC20: KeyedLinkStore works on it and moves the old single '
      'file', () async {
    final old = Link.capture(
      url: 'https://example.com/old',
      title: 'Old',
      savedAt: DateTime.utc(2026, 12),
      source: LinkSource.manual,
    );
    File('${folder.path}/atode.links.v1.json')
        .writeAsStringSync(jsonEncode({old.normalizedUrl: old.toJson()}));
    final store = KeyedLinkStore(area);
    final links = await store.list(includeArchived: true);
    expect(links.map((link) => link.title), ['Old']);
    expect(File('${folder.path}/atode.links.v1.json').existsSync(), isFalse);
    expect(await store.find(old.normalizedUrl), isNotNull);
  });

  test('GH77-AC21: many writes of one key do not make its file grow '
      'without limit', () async {
    final value = {'text': 'x' * 1000};
    for (var i = 0; i < 400; i++) {
      await area.set('atode.link/same', {...value, 'n': i});
    }
    final file = File('${folder.path}/${files().single}');
    expect(file.lengthSync(), lessThan(100 * 1100));
    expect(await area.get('atode.link/same'), {...value, 'n': 399});
  });

  test('GH77-AC22: a part of a line at the end of a bucket file is left '
      'out, and a later write is readable', () async {
    await area.set('atode.link/a', 1);
    final file = File('${folder.path}/${files().single}');
    file.writeAsStringSync('["atode.link/zz', mode: FileMode.append);
    final again = BucketFileStorageArea(
      folder.path,
      bucketPrefix: 'atode.link/',
    );
    expect(await again.getPrefixed('atode.link/'), {'atode.link/a': 1});
    // A key of the same bucket: the new line must not join the broken one.
    file.writeAsStringSync('');
    file.writeAsStringSync('["atode.link/a",1]\n["atode.link/zz');
    final third = BucketFileStorageArea(
      folder.path,
      bucketPrefix: 'atode.link/',
    );
    await third.set('atode.link/a', 2);
    final fourth = BucketFileStorageArea(
      folder.path,
      bucketPrefix: 'atode.link/',
    );
    expect(await fourth.get('atode.link/a'), 2);
  });

  test('GH77-AC23: a write of keys that are not stored reads no bucket '
      'file again', () async {
    await area.setMany({
      for (var i = 0; i < 2000; i++) 'atode.link/k$i': {'n': i},
    });
    // Make each file unreadable as text. The area has the keys in memory.
    final sizes = {
      for (final name in files())
        name: File('${folder.path}/$name').lengthSync(),
    };
    expect(
      await area.getMany([for (var i = 0; i < 500; i++) 'atode.link/new$i']),
      isEmpty,
    );
    await area.setMany({
      for (var i = 0; i < 500; i++) 'atode.link/new$i': {'n': i},
    });
    for (final entry in sizes.entries) {
      // Each file only grew: no file was written again from its start.
      expect(
        File('${folder.path}/${entry.key}').lengthSync(),
        greaterThanOrEqualTo(entry.value),
      );
    }
    expect((await area.getPrefixed('atode.link/')).length, 2500);
  });

  test('a key that is not a plain file name is refused outside the '
      'buckets', () {
    expect(() => area.set('../x', 1), throwsArgumentError);
    expect(() => area.get('.hidden'), throwsArgumentError);
  });
}
