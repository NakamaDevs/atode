import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late FakeRemote remote;
  late FixedSettings store;
  late FakeStorageArea area;
  late WorkerCommands commands;

  setUp(() {
    remote = FakeRemote();
    store = FixedSettings(settings);
    area = FakeStorageArea();
    final links = LinkService(
      settings: store,
      open: (_) => (links: remote, close: () {}),
      area: area,
      clock: () => later,
    );
    commands = WorkerCommands(links, TabSaver(links.save, SilentBadge()));
  });

  group('WorkerCommands', () {
    test('M3-AC4, GH77-AC37: save replies with the outcome', () async {
      Future<Object?> save(String? url) async => (await commands.handle({
        'type': 'save',
        'tab': {'id': 1, 'url': url, 'title': 'A'},
      }))['outcome'];

      expect(await save('https://example.com/a'), 'created');
      expect(await save('https://example.com/a'), 'duplicate');
      expect(await save(''), 'refused');
      remote.down = true;
      expect(await save('https://example.com/b'), 'queued');
      remote
        ..down = false
        ..saveRefusal = const RemoteRefusal('The account is full.');
      expect(
        await commands.handle({
          'type': 'save',
          'tab': {'id': 1, 'url': 'https://example.com/c', 'title': 'C'},
        }),
        {'outcome': 'failed', 'error': 'The account is full.'},
      );
    });

    test('GH77-AC35: list replies with one page of the server', () async {
      for (var i = 0; i < 60; i++) {
        final one = state('p$i', at: saved.add(Duration(minutes: i)));
        remote.states[one.key] = one;
      }
      final reply = await commands.handle({'type': 'list'});
      expect(reply['states'], hasLength(50));
      expect(reply['on'], isTrue);
      expect(reply['fromCache'], isFalse);
      expect(reply['waiting'], isEmpty);
      expect(
        stateFromJson((reply['states']! as List).first)!.link.url,
        'https://example.com/p59',
      );

      final more = await commands.handle({
        'type': 'list',
        'cursor': reply['cursor'],
      });
      expect(more['states'], hasLength(10));
      expect(more['cursor'], isNull);
    });

    test('GH77-AC36: search replies with the matches', () async {
      for (final path in ['dart', 'rust']) {
        remote.states[state(path).key] = state(path);
      }
      final reply = await commands.handle({'type': 'search', 'query': 'DART'});
      expect(remote.calls, ['search DART 50 -']);
      expect(
        stateFromJson((reply['states']! as List).single)!.link.url,
        'https://example.com/dart',
      );
      expect(
        (await commands.handle({'type': 'search'}))['error'],
        'The message has no query.',
      );
    });

    test(
      'M3-AC10, GH77-AC41: markRead, markUnread, and archive go to the server',
      () async {
        final one = state('a');
        remote.states[one.key] = one;
        Future<Map<String, Object?>> send(String type) => commands.handle({
          'type': type,
          'state': stateToJson(remote.states[one.key]!),
        });

        expect(await send('markRead'), {'ok': true});
        expect(remote.states[one.key]!.link.readAt, later);
        expect(await send('archive'), {'ok': true});
        expect(remote.states[one.key]!.link.archivedAt, later);

        remote.down = true;
        expect(
          (await send('markUnread'))['error'],
          'The server did not answer. Try again later.',
        );
      },
    );

    test('M3-AC10: a malformed message replies with an error', () async {
      expect(
        (await commands.handle('text'))['error'],
        'The message is not an object.',
      );
      expect(
        (await commands.handle({'type': 'fly'}))['error'],
        'Unknown message type fly.',
      );
      expect(
        (await commands.handle({'type': 'save'}))['error'],
        'The message has no tab.',
      );
      expect(
        (await commands.handle({'type': 'archive', 'state': 3}))['error'],
        'The message has no link state.',
      );
      // GH-77: the worker has no library, so it has no sync and no delete.
      for (final type in ['sync', 'delete']) {
        expect(
          (await commands.handle({'type': type}))['error'],
          'Unknown message type $type.',
        );
      }
    });
  });
}
