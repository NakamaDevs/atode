import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/file_storage_area.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('atode-mobile-'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('V2-AC6 a value set is read back, and a removed key is null', () async {
    final area = FileStorageArea(folder.path);
    expect(await area.get('a.b'), isNull);
    await area.set('a.b', {
      'n': 1,
      'l': ['x', null, true],
    });
    expect(await area.get('a.b'), {
      'n': 1,
      'l': ['x', null, true],
    });
    await area.set('a.b', 'new');
    expect(await area.get('a.b'), 'new');
    await area.remove('a.b');
    await area.remove('missing');
    expect(await area.get('a.b'), isNull);
  });

  test(
    'V2-AC6 a store opened again after a restart holds the same links',
    () async {
      final first = StorageAreaLinkStore(FileStorageArea(folder.path));
      final link = Link.capture(
        url: 'https://example.com/restart',
        title: 'Synthetic',
        savedAt: DateTime.utc(2026, 12, 13),
        source: LinkSource.manual,
      );
      expect((await first.save(link)).created, isTrue);
      expect((await first.save(link)).created, isFalse);

      final again = StorageAreaLinkStore(FileStorageArea(folder.path));
      final links = await again.list();
      expect(links.map((l) => l.url), ['https://example.com/restart']);
      expect(links.single.title, 'Synthetic');
    },
  );

  test('V2-AC6 a write leaves no temporary file behind', () async {
    final area = FileStorageArea(folder.path);
    await area.set('k', 1);
    final names = folder
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last);
    expect(names, ['k.json']);
  });

  test('V2-AC6 a key with a path separator is refused', () async {
    final area = FileStorageArea(folder.path);
    expect(() => area.set('../x', 1), throwsArgumentError);
  });
}
