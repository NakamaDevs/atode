import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/src/store/file_storage_area.dart';
import 'package:atode_cli/src/store/profile.dart';
import 'package:atode_cli/src/store/profile_area.dart';
import 'package:atode_cli/src/sync/storage_area.dart';
import 'package:atode_sync_testing/link_store_contract.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String mode(FileSystemEntity entity) =>
    (entity.statSync().mode & 0x1ff).toRadixString(8);

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('atode-cli-test-'));
  tearDown(() => temp.deleteSync(recursive: true));

  group('GH34-AC9: the link store on files meets the LinkStore contract', () {
    var count = 0;
    linkStoreContract(
      () async => KeyedLinkStore(
        openProfileArea(Directory(p.join(temp.path, 'store-${count++}'))),
      ),
    );
  });

  test('GH34-AC9: the folder has mode 700 and each file mode 600', () async {
    final folder = Directory(p.join(temp.path, 'a', 'default'));
    final area = FileStorageArea(folder);
    await area.set('atode.links.v1', {'k': 1});
    await area.set('atode.links.v1', {'k': 2});
    expect(mode(folder), '700');
    final files = folder.listSync();
    expect(files.map((f) => p.basename(f.path)), ['atode.links.v1.json']);
    expect(mode(files.single), '600');
    expect(await area.get('atode.links.v1'), {'k': 2});
  });

  test('GH34-AC9: a folder that others can read is closed on the next '
      'write', () async {
    final folder = Directory(p.join(temp.path, 'open'))..createSync();
    Process.runSync('chmod', ['755', folder.path]);
    await FileStorageArea(folder).set('atode.sync.v1', <String, Object?>{});
    expect(mode(folder), '700');
  });

  test('GH34-AC9: get returns null for a missing key, and remove deletes '
      'the file', () async {
    final area = FileStorageArea(Directory(p.join(temp.path, 'x')));
    expect(await area.get('atode.sync.v1'), isNull);
    await area.remove('atode.sync.v1');
    await area.set('atode.sync.v1', [1, 'two', null]);
    expect(await area.get('atode.sync.v1'), [1, 'two', null]);
    await area.remove('atode.sync.v1');
    expect(await area.get('atode.sync.v1'), isNull);
    expect(Directory(p.join(temp.path, 'x')).listSync(), isEmpty);
  });

  test('GH34-AC9: a stopped write leaves the old file', () async {
    final folder = Directory(p.join(temp.path, 'y'));
    final area = FileStorageArea(folder);
    await area.set('atode.links.v1', {'old': true});
    // A write that stopped after its temporary file.
    File(p.join(folder.path, 'atode.links.v1.json.999.tmp'))
        .writeAsStringSync('{"new": tr');
    expect(await area.get('atode.links.v1'), {'old': true});
    // The next write removes what the stopped write left.
    await area.set('atode.links.v1', {'old': false});
    expect(folder.listSync().map((f) => p.basename(f.path)), [
      'atode.links.v1.json',
    ]);
  });

  test('GH34-AC9: a file that is not JSON throws FormatException', () async {
    final folder = Directory(p.join(temp.path, 'z'))..createSync();
    File(p.join(folder.path, 'atode.links.v1.json')).writeAsStringSync('{');
    expect(
      FileStorageArea(folder).get('atode.links.v1'),
      throwsFormatException,
    );
  });

  test('GH34-AC9: a key cannot leave the folder', () {
    final area = FileStorageArea(Directory(p.join(temp.path, 'k')));
    for (final key in ['../x', 'a/b', '', '.', '..', 'A B']) {
      expect(() => area.get(key), throwsArgumentError, reason: key);
    }
  });

  group('GH34-AC9: the profile folder', () {
    test('is under Application Support on macOS', () {
      final profile = Profile.resolve(
        name: 'default',
        environment: {'HOME': '/Users/ana'},
        operatingSystem: 'macos',
      );
      expect(
        profile.folder.path,
        '/Users/ana/Library/Application Support/atode/default',
      );
    });

    test('is under XDG_DATA_HOME on Linux, or ~/.local/share', () {
      expect(
        Profile.resolve(
          name: 'alfred',
          environment: {'HOME': '/home/ana', 'XDG_DATA_HOME': '/data'},
          operatingSystem: 'linux',
        ).folder.path,
        '/data/atode/alfred',
      );
      expect(
        Profile.resolve(
          name: 'default',
          environment: {'HOME': '/home/ana', 'XDG_DATA_HOME': 'relative'},
          operatingSystem: 'linux',
        ).folder.path,
        '/home/ana/.local/share/atode/default',
      );
    });

    test('ATODE_HOME replaces the atode folder', () {
      expect(
        Profile.resolve(
          name: 'default',
          environment: {'HOME': '/home/ana', 'ATODE_HOME': '/tmp/atode-x'},
          operatingSystem: 'linux',
        ).folder.path,
        '/tmp/atode-x/default',
      );
    });

    test('refuses an ATODE_HOME that is not absolute', () {
      expect(
        () => Profile.resolve(
          name: 'default',
          environment: {'HOME': '/home/ana', 'ATODE_HOME': 'relative/x'},
          operatingSystem: 'linux',
        ),
        throwsFormatException,
      );
    });

    test('refuses a name that is not a simple word', () {
      for (final name in ['', '..', 'a/b', 'A', 'x' * 33, '-a', 'a b']) {
        expect(
          () => Profile.resolve(
            name: name,
            environment: {'HOME': '/home/ana'},
            operatingSystem: 'linux',
          ),
          throwsFormatException,
          reason: name,
        );
      }
    });

    test('refuses a system with no home folder', () {
      expect(
        () => Profile.resolve(
          name: 'default',
          environment: {},
          operatingSystem: 'linux',
        ),
        throwsStateError,
      );
    });
  });

  test(
    'GH34-AC5: the settings keep the server URL and never a token',
    () async {
      final folder = Directory(p.join(temp.path, 'settings'));
      final settings = ProfileSettings(FileStorageArea(folder));
      expect(await settings.serverUrl(), isNull);
      await settings.setServerUrl('https://atode.example/');
      expect(await settings.serverUrl(), 'https://atode.example/');
      final raw = jsonDecode(
        File(p.join(folder.path, 'atode.config.v1.json')).readAsStringSync(),
      ) as Map;
      expect(raw, {'serverUrl': 'https://atode.example/'});
      await settings.clear();
      expect(await settings.serverUrl(), isNull);
    },
  );

  test('GH34-AC9: the profile lock lets one process in at a time', () async {
    final folder = Directory(p.join(temp.path, 'lock'));
    final script = File(p.join(temp.path, 'holder.dart'))
      ..writeAsStringSync('''
import 'dart:io';
Future<void> main(List<String> a) async {
  final f = File(a[0]).openSync(mode: FileMode.append);
  f.lockSync(FileLock.blockingExclusive);
  stdout.writeln('locked');
  await stdin.first;
  File(a[1]).writeAsStringSync('holder done');
  f.unlockSync();
  f.closeSync();
}
''');
    final lock = ProfileLock(folder);
    await lock.run(() async {});
    final marker = p.join(temp.path, 'marker');
    final holder = await Process.start(Platform.resolvedExecutable, [
      'run',
      script.path,
      p.join(folder.path, 'lock'),
      marker,
    ]);
    final lines = holder.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await lines.first.timeout(const Duration(minutes: 1));
    String? seen;
    final step = lock.run(() async => seen = File(marker).readAsStringSync());
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(seen, isNull, reason: 'the step must wait for the other process');
    holder.stdin.writeln('go');
    await step.timeout(const Duration(seconds: 30));
    expect(seen, 'holder done');
    expect(await holder.exitCode, 0);
    expect(mode(File(p.join(folder.path, 'lock'))), '600');
  });

  test('GH34-AC9: the profile lock runs steps in order and goes on after a '
      'failed step', () async {
    final lock = ProfileLock(Directory(p.join(temp.path, 'order')));
    final order = <int>[];
    final first = lock.run(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      order.add(1);
      throw StateError('step failed');
    });
    final second = lock.run(() async => order.add(2));
    await expectLater(first, throwsStateError);
    await second;
    expect(order, [1, 2]);
  });
}
