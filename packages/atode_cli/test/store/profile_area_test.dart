import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/src/store/file_storage_area.dart';
import 'package:atode_cli/src/store/profile.dart';
import 'package:atode_cli/src/store/profile_area.dart';
import 'package:atode_cli/src/sync/link_sync.dart';
import 'package:atode_cli/src/sync/storage_area.dart';
import 'package:atode_cli/src/sync/sync_state.dart';
import 'package:atode_core/atode_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 15, 12);

Link link(int i) => Link.capture(
  url: 'https://example.com/$i',
  title: 'Link $i',
  savedAt: noon.add(Duration(seconds: i)),
  source: LinkSource.manual,
);

String mode(FileSystemEntity entity) =>
    (entity.statSync().mode & 0x1ff).toRadixString(8);

/// The size and the change time of each file of [folder], by name.
Map<String, String> stamps(Directory folder) => {
  for (final file in folder.listSync().whereType<File>())
    p.basename(
      file.path,
    ): '${file.lengthSync()} ${file.lastModifiedSync().microsecondsSinceEpoch}',
};

/// A sync object on [folder], as one program opens it.
LinkSync open(Directory folder) {
  final area = openProfileArea(folder);
  return LinkSync(
    store: KeyedLinkStore(area),
    state: SyncStateStore(area),
    lock: ProfileLock(folder),
    clock: () => noon,
  );
}

/// The records of a backup by the url in each one. The broken record has
/// none, so its key is ''.
Future<Map<Object?, Object?>> recordsOf(KeyedStorageArea area) async => {
  await for (final page in await storedLinkPages(area, size: 2))
    for (final record in page)
      (record is Map ? record['normalizedUrl'] : null) ?? '': record,
};

void main() {
  late Directory temp;
  late Directory folder;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('atode-cli-test-');
    folder = Directory(p.join(temp.path, 'default'));
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('GH77-AC46: a save in a profile writes one bucket file', () async {
    final sync = open(folder);
    await sync.store.writeAll(put: [for (var i = 0; i < 2000; i++) link(i)]);
    // The file times have a resolution of one second on some systems.
    final before = stamps(folder);

    final result = await sync.saveLocal(link(5000));

    expect(result.created, isTrue);
    final after = stamps(folder);
    final changed = [
      for (final name in after.keys)
        if (after[name] != before[name]) name,
    ];
    expect(changed.where((name) => name.startsWith('bucket-')), hasLength(1));
    expect(changed.toSet().difference({'atode.sync.v1.json', 'lock'}), {
      changed.firstWhere((name) => name.startsWith('bucket-')),
    });
    expect(
      File(p.join(folder.path, 'atode.links.v1.json')).existsSync(),
      false,
    );
  });

  test(
    'GH77-AC47: the first use moves the old file and loses nothing',
    () async {
      // The profile of an older version: one file with every link.
      final old = FileStorageArea(folder);
      final rich = link(1).copyWith(
        customAttributes: {
          'goodlinks': {'summary': 'A long text', 'starred': true},
        },
        tags: ['a', 'b'],
      );
      final read = link(2).markRead(noon);
      final unreadable = {'url': 7};
      await old.set('atode.links.v1', {
        rich.normalizedUrl: rich.toJson(),
        read.normalizedUrl: read.toJson(),
        link(3).normalizedUrl: link(3).toJson(),
        'https://example.com/broken': unreadable,
      });
      final queue = SyncState(
        serverUrl: 'https://atode.example/',
        cursor: '41',
        pending: [link(3).normalizedUrl],
        changes: {
          read.normalizedUrl: PendingChange(readChangedAt: noon),
          link(9).normalizedUrl: PendingChange.deleted(link(9), noon),
        },
      );
      await SyncStateStore(old).write(queue);
      final queueText = File(p.join(folder.path, 'atode.sync.v1.json'))
          .readAsStringSync();

      final sync = open(folder);

      expect(await sync.store.find(rich.normalizedUrl), rich);
      expect(await sync.store.find(read.normalizedUrl), read);
      expect(await sync.store.find(link(3).normalizedUrl), link(3));
      expect(await sync.store.list(includeArchived: true), hasLength(3));
      final records = await recordsOf(openProfileArea(folder));
      expect(records[''], unreadable);
      expect(records, hasLength(4));
      expect(
        File(p.join(folder.path, 'atode.sync.v1.json')).readAsStringSync(),
        queueText,
      );
      expect(
        File(p.join(folder.path, 'atode.links.v1.json')).existsSync(),
        false,
      );
    },
  );

  test('GH77-AC50: the files of a profile are private', () async {
    final sync = open(folder);
    await sync.saveLocal(link(1));

    expect(mode(folder), '700');
    final files = folder.listSync();
    expect(
      files.map((file) => p.basename(file.path)).toSet(),
      containsAll(['atode.sync.v1.json', 'lock']),
    );
    expect(
      files.where((file) => p.basename(file.path).startsWith('bucket-')),
      hasLength(1),
    );
    for (final file in files) {
      expect(mode(file), '600', reason: p.basename(file.path));
    }
  });

  test('GH77-AC53: two programs share one profile folder', () async {
    final first = open(folder);
    final second = open(folder);
    // Each program read the folder before the other wrote.
    expect(await first.store.list(), isEmpty);
    expect(await second.store.list(), isEmpty);

    await first.saveLocal(link(1));
    expect(await second.store.find(link(1).normalizedUrl), link(1));

    await second.saveLocal(link(2));
    await second.changeLocal(
      link(1).normalizedUrl,
      (current) => current.markRead(noon),
      noon,
    );
    expect(await first.store.find(link(2).normalizedUrl), link(2));
    expect((await first.store.find(link(1).normalizedUrl))!.isRead, isTrue);
    expect((await first.state.read()).pending, [
      link(1).normalizedUrl,
      link(2).normalizedUrl,
    ]);
  });

  test('GH77-AC54: the records of a backup have every link and every '
      'field', () async {
    final sync = open(folder);
    final rich = link(1).copyWith(
      customAttributes: {
        'goodlinks': {'summary': 'A long text'},
      },
    );
    await sync.store.writeAll(put: [rich, link(2)]);

    final records = await recordsOf(openProfileArea(folder));

    expect(jsonDecode(jsonEncode(records)), {
      rich.normalizedUrl: jsonDecode(jsonEncode(rich.toJson())),
      link(2).normalizedUrl: jsonDecode(jsonEncode(link(2).toJson())),
    });
  });

  test('GH94-AC3: the pages have each record one time, sorted', () async {
    final sync = open(folder);
    final links = [for (var i = 0; i < 400; i++) link(i)];
    await sync.store.writeAll(put: links);
    await sync.store.writeAll(
      put: [for (final link in links.take(200)) link.markRead(noon)],
      remove: [for (final link in links.skip(390)) link.normalizedUrl],
    );
    final area = openProfileArea(folder);
    await area.set('${KeyedLinkStore.keyPrefix}https://zzz.example/', 'odd');
    final stored = await area.getPrefixed(KeyedLinkStore.keyPrefix);
    final keys = stored.keys.toList()..sort();
    expect(keys, hasLength(391));
    for (final size in [1, 7, 1000]) {
      final pages = await (await storedLinkPages(
        openProfileArea(folder),
        size: size,
      )).toList();
      expect(pages.every((page) => page.length <= size), isTrue);
      expect(
        [for (final page in pages) ...page],
        [for (final key in keys) stored[key]],
      );
    }
  });
}
