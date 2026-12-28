import 'dart:convert';
import 'dart:io';

import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/share_inbox.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Directory temp;
  late String inbox;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('atode-inbox-');
    inbox = '${temp.path}/inbox';
    Directory(inbox).createSync();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  File write(String name, Object? body) =>
      File('$inbox/$name')
        ..writeAsStringSync(body is String ? body : jsonEncode(body));

  Map<String, Object?> record({
    String? url = 'https://example.com/a',
    String? text,
    String? subject = 'Synthetic A',
    String at = '2026-12-14T09:00:00Z',
  }) => {'v': 1, 'url': url, 'text': text, 'subject': subject, 'at': at};

  List<String> names(String folder) => Directory(folder).existsSync()
      ? (Directory(folder)
            .listSync()
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last)
            .toList()
          ..sort())
      : const [];

  test('GH19-AC3 a valid file is received once, then deleted', () async {
    write('6F1C2A90-0000-4000-8000-000000000001.json', record());
    final received = <SharedItem>[];
    await ShareInbox(inbox).drain((item) async {
      received.add(item);
      return true;
    });
    expect(received, hasLength(1));
    expect(received.single.url, 'https://example.com/a');
    expect(received.single.subject, 'Synthetic A');
    expect(received.single.text, isNull);
    expect(names(inbox), isEmpty);
  });

  test('GH19-AC3 files are read in the order of "at"', () async {
    write(
      'B.json',
      record(url: 'https://example.com/late', at: '2026-12-14T10:00:00Z'),
    );
    write(
      'A.json',
      record(url: 'https://example.com/early', at: '2026-12-14T08:00:00Z'),
    );
    final urls = <String?>[];
    await ShareInbox(inbox).drain((item) async {
      urls.add(item.url);
      return true;
    });
    expect(urls, ['https://example.com/early', 'https://example.com/late']);
  });

  test('GH19-AC3 two files for one URL give one link', () async {
    write('A.json', record());
    write('B.json', record(at: '2026-12-14T09:00:01Z'));
    final controller = controllerFor(memoryArea());
    await ShareInbox(inbox).drain(controller.receive);
    expect(controller.live.loaded, hasLength(1));
    expect(controller.status, 'Already saved');
    expect(names(inbox), isEmpty);
  });

  test('GH19-AC4 bad files move to rejected/ and are not received', () async {
    write('C0FFEE-1.json', '{not json');
    write('C0FFEE-2.json', {...record(), 'v': 2});
    write('C0FFEE-3.json', {...record(), 'url': 42});
    write('C0FFEE-4.json', [1, 2]);
    write('C0FFEE-5.json', {...record(), 'at': null});
    write('C0FFEE-6.json', {...record(), 'subject': 'x' * (65 * 1024)});
    write('notes.txt', 'hello');
    var calls = 0;
    await ShareInbox(inbox).drain((_) async {
      calls++;
      return true;
    });
    expect(calls, 0);
    expect(names(inbox), isEmpty);
    expect(names('$inbox/rejected'), [
      'C0FFEE-1.json',
      'C0FFEE-2.json',
      'C0FFEE-3.json',
      'C0FFEE-4.json',
      'C0FFEE-5.json',
      'C0FFEE-6.json',
      'notes.txt',
    ]);
  });

  test('GH19-AC4 dot files and the .tmp folder are left alone', () async {
    Directory('$inbox/.tmp').createSync();
    File('$inbox/.tmp/A.json').writeAsStringSync(jsonEncode(record()));
    File('$inbox/.DS_Store').writeAsStringSync('x');
    var calls = 0;
    await ShareInbox(inbox).drain((_) async {
      calls++;
      return true;
    });
    expect(calls, 0);
    expect(File('$inbox/.tmp/A.json').existsSync(), isTrue);
    expect(File('$inbox/.DS_Store').existsSync(), isTrue);
  });

  test('GH19-AC6 a failed save keeps the file for the next time', () async {
    write('A.json', record());
    await ShareInbox(inbox).drain((_) async => false);
    expect(names(inbox), ['A.json']);
    await ShareInbox(inbox).drain((_) => Future.error(StateError('disk')));
    expect(names(inbox), ['A.json']);
  });

  test('a missing inbox folder is not an error', () async {
    await ShareInbox('${temp.path}/none').drain((_) async => true);
  });

  group('the Android inbox (GH-169)', () {
    // The file that MainActivity writes. The URL is in the text.
    Map<String, Object?> shared({
      String text = 'Synthetic https://example.com/a',
      String at = '2026-12-13T08:59:59.750Z',
    }) => record(url: null, text: text, subject: null, at: at);

    test('GH169-AC1 a share waits until an engine reads it', () async {
      write('A.json', shared());
      // The first activity ended before Dart read the inbox: only the file
      // is left for the engine of the next one.
      final controller = controllerFor(memoryArea());
      await ShareInbox.android(inbox).drain(controller.receive);
      expect(controller.status, 'Saved');
      expect(controller.live.loaded.single.url, 'https://example.com/a');
      expect(names(inbox), isEmpty);
    });

    test('GH169-AC2 a share that was saved is not read again', () async {
      write('A.json', shared());
      final area = memoryArea();
      await ShareInbox.android(inbox).drain(controllerFor(area).receive);

      final next = controllerFor(area);
      await next.load();
      await ShareInbox.android(inbox).drain(next.receive);
      expect(next.status, isNull);
      expect(next.live.loaded, hasLength(1));
    });

    test('GH169-AC3 an end between the save and the delete gives one link '
        'and "Saved"', () async {
      write('A.json', shared());
      final area = memoryArea();
      await ShareInbox.android(inbox).drain((item) async {
        await controllerFor(area).receive(item);
        return false; // The process ended: nobody deleted the file.
      });
      expect(names(inbox), ['A.json']);

      final next = controllerFor(area);
      await ShareInbox.android(inbox).drain(next.receive);
      expect(next.status, 'Saved');
      expect(next.live.loaded, hasLength(1));
      expect(names(inbox), isEmpty);
    });

    test('GH169-AC3 a link from before the share is "Already saved"', () async {
      final controller = controllerFor(memoryArea());
      await controller.receive(SharedItem(text: 'https://example.com/a'));
      write('A.json', shared(at: '2026-12-13T09:00:00.001Z'));
      await ShareInbox.android(inbox).drain(controller.receive);
      expect(controller.status, 'Already saved');
      expect(controller.live.loaded, hasLength(1));
    });

    test('GH169-AC1 a long text with a link is saved', () async {
      final controller = controllerFor(memoryArea());
      write('A.json', shared(text: '${'x ' * 200000}https://example.com/a'));
      await ShareInbox.android(inbox).drain(controller.receive);
      expect(controller.status, 'Saved');
      expect(names('$inbox/rejected'), isEmpty);
    });

    test('GH169-AC6 a second read on iOS still says "Already saved"', () async {
      write('A.json', shared());
      final controller = controllerFor(memoryArea());
      await ShareInbox(inbox).drain((item) async {
        await controller.receive(item);
        return false;
      });
      await ShareInbox(inbox).drain(controller.receive);
      expect(controller.status, 'Already saved');
    });
  });
}
