import 'dart:async';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

final class SilentBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async {}
}

void main() {
  late InMemoryLinkStore store;
  late WorkerCommands commands;
  final saved = DateTime.utc(2026, 12, 7, 9);
  final later = DateTime.utc(2026, 12, 7, 10);
  const url = 'https://example.com/a';

  setUp(() {
    store = InMemoryLinkStore();
    commands = WorkerCommands(
      store,
      TabSaver(store, SilentBadge(), clock: () => saved),
      clock: () => later,
    );
  });

  Future<Link> stored() async => (await store.find(url))!;

  group('WorkerCommands', () {
    test('M3-AC10: overlapping changes to one link keep every write', () async {
      final chromeStore = StorageAreaLinkStore(FakeStorageArea());
      final worker = WorkerCommands(
        chromeStore,
        TabSaver(chromeStore, SilentBadge(), clock: () => saved),
        clock: () => later,
      );
      await worker.handle({
        'type': 'save',
        'tab': {'id': 1, 'url': url, 'title': 'A'},
      });
      // Two popup clicks before the first reply comes back.
      final replies = await Future.wait([
        worker.handle({'type': 'markRead', 'normalizedUrl': url}),
        worker.handle({'type': 'archive', 'normalizedUrl': url}),
      ]);
      expect(replies, everyElement({'ok': true}));
      final link = (await chromeStore.find(url))!;
      expect(link.readAt, later, reason: 'markRead was lost');
      expect(link.archivedAt, later);
    });

    test('M3-AC4: save replies with the outcome', () async {
      final message = {
        'type': 'save',
        'tab': {'id': 4, 'url': url, 'title': 'A'},
      };
      expect(await commands.handle(message), {'outcome': 'created'});
      expect(await commands.handle(message), {'outcome': 'duplicate'});
      expect(
        await commands.handle({
          'type': 'save',
          'tab': {'id': 4, 'url': 'chrome://extensions', 'title': 'x'},
        }),
        {'outcome': 'refused'},
      );
      expect((await stored()).title, 'A');
    });

    test(
      'M3-AC10: markRead, markUnread, archive, and delete change the store',
      () async {
        await commands.handle({
          'type': 'save',
          'tab': {'id': 4, 'url': url, 'title': 'A'},
        });
        expect(
          await commands.handle({'type': 'markRead', 'normalizedUrl': url}),
          {'ok': true},
        );
        expect((await stored()).readAt, later);
        await commands.handle({'type': 'markUnread', 'normalizedUrl': url});
        expect((await stored()).readAt, isNull);
        await commands.handle({'type': 'archive', 'normalizedUrl': url});
        expect((await stored()).archivedAt, later);
        expect(
          await commands.handle({'type': 'delete', 'normalizedUrl': url}),
          {'ok': true},
        );
        expect(await store.find(url), isNull);
      },
    );

    test('GH69-AC14: delete refuses a live link and keeps it', () async {
      await commands.handle({
        'type': 'save',
        'tab': {'id': 4, 'url': url, 'title': 'A'},
      });
      expect(
        await commands.handle({'type': 'delete', 'normalizedUrl': url}),
        {'error': 'Archive the link first.'},
      );
      expect(await store.find(url), isNotNull);
    });

    test('M3-AC10: a change to a missing link replies with an error', () async {
      for (final type in ['markRead', 'markUnread', 'archive', 'delete']) {
        final reply = await commands.handle({
          'type': type,
          'normalizedUrl': url,
        });
        expect(reply.keys, ['error'], reason: type);
      }
    });

    test('M3-AC10: a malformed message replies with an error', () async {
      for (final message in <Object?>[
        null,
        'save',
        <String, Object?>{},
        {'type': 'unknown'},
        {'type': 'save'},
        {'type': 'save', 'tab': 'x'},
        {'type': 'markRead'},
        {'type': 'delete', 'normalizedUrl': 3},
      ]) {
        final reply = await commands.handle(message);
        expect(reply.keys, ['error'], reason: '$message');
      }
      expect(await store.list(includeArchived: true), isEmpty);
    });

    test(
      'M11-AC15: changes and deletes report to the sync with their time',
      () async {
        final changed = <(Link, Link, DateTime)>[];
        final deleted = <(Link, DateTime)>[];
        final worker = WorkerCommands(
          store,
          TabSaver(store, SilentBadge(), clock: () => saved),
          clock: () => later,
          onChanged: (before, after, at) => changed.add((before, after, at)),
          onDeleted: (link, at) => deleted.add((link, at)),
        );
        await worker.handle({
          'type': 'save',
          'tab': {'id': 1, 'url': url, 'title': 'A'},
        });
        final first = await stored();
        await worker.handle({'type': 'markRead', 'normalizedUrl': url});
        expect(changed.single, (first, first.markRead(later), later));
        // A live link is not deleted, and nothing is reported (GH69-AC14).
        await worker.handle({'type': 'delete', 'normalizedUrl': url});
        expect(deleted, isEmpty);
        await worker.handle({'type': 'archive', 'normalizedUrl': url});
        await worker.handle({'type': 'delete', 'normalizedUrl': url});
        expect(deleted.single, (
          first.markRead(later).archive(later),
          later,
        ));
        // A failed delete reports nothing.
        await worker.handle({'type': 'delete', 'normalizedUrl': url});
        expect(deleted, hasLength(1));
      },
    );

    test('M11-AC17: a change is recorded after the store write, inside the '
        'shared lock, before the reply', () async {
      final lock = SerialLock();
      final seen = <Link?>[];
      final recorded = Completer<void>();
      final worker = WorkerCommands(
        store,
        TabSaver(store, SilentBadge(), clock: () => saved),
        clock: () => later,
        lock: lock,
        onChanged: (before, after, at) async {
          seen.add(await store.find(after.normalizedUrl));
          await recorded.future;
        },
      );
      await worker.handle({
        'type': 'save',
        'tab': {'id': 1, 'url': url, 'title': 'A'},
      });
      final first = await stored();
      var replied = false;
      final reply = worker
          .handle({'type': 'markRead', 'normalizedUrl': url})
          .then((_) => replied = true);
      var lockFree = false;
      final probe = lock.run(() async => lockFree = true);
      await pumpEventQueue();
      expect(seen, [first.markRead(later)]);
      expect(replied, isFalse);
      expect(lockFree, isFalse);
      recorded.complete();
      await reply;
      await probe;
      expect(lockFree, isTrue);
    });
  });
}
