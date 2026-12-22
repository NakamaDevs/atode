import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late FakeStorageArea area;
  late FakeRemote remote;
  late FixedSettings store;
  late LinkService service;
  late int alarms;
  late int closed;
  late DateTime now;

  setUp(() {
    area = FakeStorageArea();
    remote = FakeRemote();
    store = FixedSettings(settings);
    alarms = 0;
    closed = 0;
    now = later;
    service = LinkService(
      settings: store,
      open: (_) => (links: remote, close: () => closed++),
      area: area,
      clock: () => now,
      armAlarm: () => alarms++,
    );
  });

  Future<List<String>> outboxUrls() async => [
    for (final state in await Outbox(area).read()) state.link.url,
  ];

  group('save', () {
    test('GH77-AC37 a save goes to the server at once', () async {
      final first = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      final second = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      expect(first.outcome, SaveStatus.created);
      expect(second.outcome, SaveStatus.duplicate);
      expect(remote.calls, [
        'save https://example.com/a',
        'save https://example.com/a',
      ]);
      expect(remote.states.values.single.link.source.name, 'chromeExtension');
      expect(remote.states.values.single.link.savedAt, later);
      expect(await outboxUrls(), isEmpty);
      expect(closed, 2);
    });

    test('GH77-AC38 a save with no answer waits in the outbox', () async {
      remote.down = true;
      final first = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      final second = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      expect(first.outcome, SaveStatus.queued);
      expect(second.outcome, SaveStatus.duplicate);
      expect(await outboxUrls(), ['https://example.com/a']);
      expect(alarms, greaterThan(0));
    });

    test('GH77-AC38 a save with no server waits in the outbox', () async {
      store.value = null;
      final result = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      expect(result.outcome, SaveStatus.queued);
      expect(await outboxUrls(), ['https://example.com/a']);
      expect(remote.calls, isEmpty);
    });

    test('a page that is not a link is refused, and nothing waits', () async {
      final result = await service.save(url: '', title: 'Empty');
      expect(result.outcome, SaveStatus.refused);
      expect(await outboxUrls(), isEmpty);
    });

    test('GH40-AC19 a save that a full account refuses waits in the outbox, '
        'and the list has the message of the server', () async {
      remote.saveRefusal = const RemoteRefusal(
        'The account is full.',
        later: true,
      );
      remote.updateRefusal = remote.saveRefusal;
      final result = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      expect(result.outcome, SaveStatus.queued);
      expect(result.error, 'The account is full.');
      expect(await outboxUrls(), ['https://example.com/a']);

      final page = await service.list();
      expect(page.waiting, hasLength(1));
      expect(page.error, 'The account is full.');

      // The account has room again: the save goes, and the message too.
      remote.updateRefusal = null;
      final after = await service.list();
      expect(after.waiting, isEmpty);
      expect(after.error, isNull);
      expect(after.states.single.link.url, 'https://example.com/a');
    });

    test('a save that the server refuses fails with its message', () async {
      remote.saveRefusal = const RemoteRefusal('The account is full.');
      final result = await service.save(
        url: 'https://example.com/a',
        title: 'A',
      );
      expect(result.outcome, SaveStatus.failed);
      expect(result.error, 'The account is full.');
      expect(await outboxUrls(), isEmpty);
    });
  });

  group('outbox', () {
    test('GH77-AC39 the worker sends the outbox in batches of 100', () async {
      final outbox = Outbox(area);
      for (var i = 0; i < 150; i++) {
        await outbox.add(state('p$i'));
      }
      remote.down = true;
      await service.sendOutbox();
      expect(await outbox.read(), hasLength(150));
      expect(alarms, 1);

      remote
        ..down = false
        ..calls.clear();
      await service.sendOutbox();
      expect(remote.calls, ['update 100', 'update 50']);
      expect(await outbox.read(), isEmpty);
      expect(remote.states, hasLength(150));
      expect(alarms, 1);
    });

    test('GH111-AC6 a save that waited changes no field of a link that the '
        'server has', () async {
      final changed = saved.add(const Duration(minutes: 1));
      final full = LinkState(
        link: link('a')
            .copyWith(
              tags: ['dart', 'session:work'],
              favorite: true,
              customAttributes: const {
                'atode': {'note': 'n'},
              },
            )
            .markRead(changed)
            .archive(changed),
        readChangedAt: changed,
        archivedChangedAt: changed,
        tagsChangedAt: changed,
        favoriteChangedAt: changed,
        attributesChangedAt: changed,
      );
      remote
        ..states[full.key] = full
        ..down = true;
      // The clock of the service is later than each clock of the link.
      final result = await service.save(url: full.link.url, title: 'Again');
      expect(result.outcome, SaveStatus.queued);
      expect(
        (await Outbox(area).read()).single.link.savedAt.isAfter(changed),
        isTrue,
      );

      remote.down = false;
      await service.sendOutbox();
      expect(await Outbox(area).read(), isEmpty);
      expect(remote.states[full.key], full);
    });

    test('GH77-AC39 a batch with no answer stays in the outbox', () async {
      final outbox = Outbox(area);
      for (var i = 0; i < 120; i++) {
        await outbox.add(state('p$i'));
      }
      remote.failAfterUpdates = 1;
      await service.sendOutbox();
      expect(await outbox.read(), hasLength(20));
      expect(remote.states, hasLength(100));
    });

    test('GH77-AC39 a save that got an answer sends the outbox', () async {
      await Outbox(area).add(state('waits'));
      await service.save(url: 'https://example.com/a', title: 'A');
      expect(remote.calls, ['save https://example.com/a', 'update 1']);
      expect(await outboxUrls(), isEmpty);
    });

    test('an outbox value that is not readable reads as empty', () async {
      await area.set(Outbox.key, 'not a list');
      expect(await Outbox(area).read(), isEmpty);
    });
  });

  group('list', () {
    setUp(() {
      for (var i = 0; i < 60; i++) {
        final one = state(
          'p${i.toString().padLeft(2, '0')}',
          at: saved.add(Duration(minutes: i)),
        );
        remote.states[one.key] = one;
      }
    });

    test('GH77-AC35 the list comes from one link.recent call', () async {
      final page = await service.list();
      expect(remote.calls, ['recent 50 -']);
      expect(page.states, hasLength(50));
      expect(page.states.first.link.url, 'https://example.com/p59');
      expect(page.cursor, isNotNull);
      expect(page.fromCache, isFalse);
      expect(page.on, isTrue);

      final more = await service.list(cursor: page.cursor);
      expect(more.states, hasLength(10));
      expect(more.cursor, isNull);
    });

    test('GH77-AC35 the list sends the outbox first', () async {
      await Outbox(area).add(state('waits', at: later));
      final page = await service.list();
      expect(remote.calls, ['update 1', 'recent 50 -']);
      expect(page.waiting, isEmpty);
      expect(page.states.first.link.url, 'https://example.com/waits');
    });

    test('GH77-AC40 the cache has the last first page, at most 50', () async {
      await service.list();
      final cached = await RecentCache(area).read();
      expect(cached, hasLength(50));

      // A later page and a search do not change the cache.
      await service.list(cursor: '50');
      await service.search('p0');
      expect(await RecentCache(area).read(), cached);

      remote.down = true;
      final page = await service.list();
      expect(page.fromCache, isTrue);
      expect(page.states, cached);
      expect(page.cursor, isNull);
    });

    test('GH77-AC40 with no server the list is the outbox only', () async {
      store.value = null;
      await Outbox(area).add(state('waits'));
      final page = await service.list();
      expect(page.on, isFalse);
      expect(page.states, isEmpty);
      expect(page.waiting.single.link.url, 'https://example.com/waits');
      expect(remote.calls, isEmpty);
    });

    test('a refusal of the server comes as the error of the page', () async {
      remote.refusal = const RemoteRefusal('Update Atode.');
      final page = await service.list();
      expect(page.error, 'Update Atode.');
      expect(page.states, isEmpty);
      expect(page.fromCache, isFalse);
    });

    test('GH77-AC36 a search goes to link.search', () async {
      final page = await service.search('p5');
      expect(remote.calls, ['search p5 50 -']);
      expect(page.states, hasLength(10));
      expect(page.fromCache, isFalse);

      remote.down = true;
      final none = await service.search('p5');
      expect(none.states, isEmpty);
      expect(none.error, isNotNull);
    });

    test('sign-out removes the cache and keeps the outbox', () async {
      await service.list();
      await Outbox(area).add(state('waits'));
      await service.signedOut();
      expect(await RecentCache(area).read(), isEmpty);
      expect(await outboxUrls(), ['https://example.com/waits']);
    });
  });

  group('change', () {
    test('GH77-AC41 a change goes to the server with a new clock', () async {
      final one = state('a');
      remote.states[one.key] = one;

      await service.change('markRead', one);
      expect(remote.calls, ['update 1']);
      expect(remote.states[one.key]!.link.readAt, later);
      expect(remote.states[one.key]!.readChangedAt, later);

      final read = remote.states[one.key]!;
      now = later.add(const Duration(minutes: 1));
      await service.change('markUnread', read);
      expect(remote.states[one.key]!.link.readAt, isNull);
      expect(remote.states[one.key]!.readChangedAt, now);

      await service.change('archive', read);
      expect(remote.states[one.key]!.link.archivedAt, now);
      expect(remote.states[one.key]!.archivedChangedAt, now);
    });

    test(
      'GH77-AC41 a change with no answer throws and queues nothing',
      () async {
        remote.down = true;
        await expectLater(
          service.change('markRead', state('a')),
          throwsA(isA<NoAnswer>()),
        );
        store.value = null;
        await expectLater(
          service.change('archive', state('a')),
          throwsA(isA<NoAnswer>()),
        );
        expect(await outboxUrls(), isEmpty);
      },
    );
  });

  test('a state keeps each field through its JSON form', () {
    final one = state('a').copyWith(
      link: link('a').markRead(later).archive(later),
      readChangedAt: later,
      archivedChangedAt: later,
      deletedAt: later,
    );
    expect(stateFromJson(stateToJson(one)), one);
    expect(stateFromJson('no'), isNull);
    expect(stateFromJson({'link': 3}), isNull);
  });
}
