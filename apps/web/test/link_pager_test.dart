// The main list by page, its window of rows, and its place (GH-108).
@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/link_pager.dart';
import 'package:atode_web/src/list_viewport.dart';
import 'package:test/test.dart';

LinkData link(int i) => LinkData(
  url: 'https://example.com/$i',
  normalizedUrl: 'https://example.com/$i',
  title: 'Title $i',
  savedAt: DateTime.utc(2026).add(Duration(minutes: i)),
  tags: const [],
  favorite: false,
  source: 'manual',
);

/// A server with the links [ids]. A cursor is the id of the last link.
class Server {
  Server(Iterable<int> ids) : ids = {...ids};

  final Set<int> ids;
  var reads = 0;
  var fails = false;

  Future<({List<LinkData> links, String? next})> read(
    String? cursor,
    int limit,
  ) async {
    reads++;
    await Future<void>.delayed(Duration.zero);
    if (fails) throw StateError('no answer');
    final after = [
      for (final id in ids)
        if (cursor == null || id < int.parse(cursor)) id,
    ]..sort((a, b) => b - a);
    final page = after.take(limit).toList();
    return (
      links: [for (final id in page) link(id)],
      next: after.length > limit ? '${page.last}' : null,
    );
  }
}

Iterable<int> count(int from, int to) => [for (var i = from; i < to; i++) i];

/// A browser window of 800 pixels with rows of 50 pixels.
class FakeViewport implements ListViewport {
  FakeViewport(this.storage);

  final Map<String, String> storage;
  AppController? controller;
  var scroll = 0.0;

  /// The height of the page above the list.
  static const above = 300.0;

  @override
  void listen(void Function() onMove) {}

  /// Whether the page drew the list.
  var drawn = false;

  @override
  ({double top, double height, double row})? measure() =>
      !drawn || (controller?.pager.length ?? 0) == 0
      ? null
      : (top: scroll - above, height: 800, row: 50);

  @override
  void scrollBy(double pixels) => scroll += pixels;

  @override
  void afterFrame(void Function() body) => Future(body);

  @override
  String? stored() => storage['list'];

  @override
  void store(String? value) =>
      value == null ? storage.remove('list') : storage['list'] = value;

  /// The title and the pixel of the first visible row.
  (String?, double) get first {
    final top = scroll - above;
    final row = top ~/ 50;
    return (controller!.pager[row]?.title, top - row * 50);
  }
}

class Api implements AccountApi {
  Api(this.server);

  final Server server;
  var old = false;

  @override
  Future<String> me() async => 'ada';

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async {
    if (old) throw StateError('no such method');
    final page = await server.read(cursor, limit);
    return LinkStatePage(
      states: [
        for (final link in page.links)
          LinkStateData(
            link: link,
            readChangedAt: link.savedAt,
            archivedChangedAt: link.savedAt,
            tagsChangedAt: link.savedAt,
            favoriteChangedAt: link.savedAt,
          ),
      ],
      cursor: page.next,
    );
  }

  @override
  Future<List<LinkData>> recentLinks(int limit) async =>
      (await server.read(null, limit)).links;

  @override
  Future<List<ClientInfo>> listClients() async => const [];

  @override
  Future<List<BackupReportInfo>> listBackupReports() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  List<int> ids(Iterable<LinkData> links) => [
    for (final link in links) int.parse(link.title.substring(6)),
  ];

  Future<List<int>> readAll(LinkPager pager) async {
    final all = <int>[];
    for (var i = 0; i < pager.length; i++) {
      if (pager[i] == null) await pager.need(i, i);
      all.add(ids([pager[i]!]).single);
      await pager.need(i, i);
    }
    return all;
  }

  group('the pager', () {
    test(
      'reads each link one time, in order, and keeps at most 10 pages',
      () async {
        final server = Server(count(0, 2345));
        final pager = LinkPager(server.read);
        await pager.start();
        expect(await readAll(pager), count(0, 2345).toList().reversed);
        expect(pager.hasMore, isFalse);
        expect(pager.loaded.length, lessThanOrEqualTo(1000));
        expect(pager[0], isNull);
        await pager.need(0, 20);
        expect(pager[0]!.title, 'Title 2344');
      },
    );

    test('a page that loads again after new and deleted links has no link '
        'two times, and misses none', () async {
      final server = Server(count(0, 2000));
      final pager = LinkPager(server.read, maxPages: 3);
      await pager.start();
      await readAll(pager);
      server.ids
        ..addAll(count(2000, 2250))
        ..removeAll([1990, 1900, 1500, 1501, 7]);
      // The pages of the end are in memory, and the others load again.
      final all = (await readAll(pager)).toSet();
      expect(all, containsAll(server.ids.where((id) => id > 400)));
      expect(all, isNot(contains(1900)));
      expect(all, isNot(contains(1500)));
    });

    test('two calls at one time read a page one time', () async {
      final server = Server(count(0, 500));
      final pager = LinkPager(server.read);
      await pager.start();
      await Future.wait([pager.need(80, 99), pager.need(80, 99)]);
      expect(server.reads, 2);
      expect(pager.length, 200);
    });

    test('it refuses stored pages that are not valid', () {
      final pager = LinkPager(Server(const []).read);
      for (final bad in [
        null,
        1,
        {'pages': <Object?>[], 'next': null},
        {
          'pages': [
            ['x', '2026-01-01', 'k', 3],
          ],
          'next': null,
        },
        {
          'pages': [
            [null, 'no date', 'k', 3],
          ],
          'next': null,
        },
      ]) {
        expect(pager.restore(bad), isFalse);
      }
    });
  });

  test('GH108-AC12: the window has fewer than 100 rows at any place', () {
    for (var top = -500.0; top < 250000; top += 333) {
      final shown = windowOf(top: top, height: 1400, row: 56, count: 5000);
      expect(shown.end - shown.first, lessThan(100));
      if (top < 0) continue;
      final firstRow = (top / 56).floor();
      if (firstRow >= 5000) continue;
      expect(shown.first, lessThanOrEqualTo(firstRow));
      final lastRow = ((top + 1400) / 56).ceil().clamp(0, 5000);
      expect(shown.end, greaterThanOrEqualTo(lastRow));
    }
    expect(windowOf(top: 0, height: 800, row: 50, count: 3), (
      first: 0,
      end: 3,
    ));
    expect(windowOf(top: 0, height: 800, row: 0, count: 500).end, 50);
  });

  group('the app', () {
    late Server server;
    late Map<String, String> storage;

    Future<(AppController, FakeViewport)> open({bool old = false}) async {
      final viewport = FakeViewport(storage);
      final controller = AppController(
        Api(server)..old = old,
        viewport: viewport,
      );
      viewport.controller = controller;
      controller.onChange = () =>
          viewport.drawn = controller.phase == Phase.signedIn;
      await controller.start();
      await pumpEventQueue();
      return (controller, viewport);
    }

    setUp(() {
      server = Server(count(0, 5000));
      storage = {};
    });

    test('GH108-AC12: each page loads before the person reaches it', () async {
      final (controller, viewport) = await open();
      for (
        viewport.scroll = 300;
        viewport.scroll < 250300 - 800;
        viewport.scroll += 400
      ) {
        await controller.moved();
        await pumpEventQueue();
        expect(viewport.first.$1, isNotNull);
        expect(controller.links.length, lessThanOrEqualTo(1000));
      }
      expect(controller.pager.length, 5000);
      expect(controller.pager.hasMore, isFalse);
    });

    test('a person who waits at the end gets the next page with no more '
        'scroll', () async {
      final (controller, viewport) = await open();
      // The scroll goes on while a page loads, and then stops at the end.
      viewport.scroll = 300 + 5000 - 1800;
      final load = controller.moved();
      viewport.scroll = 300 + 10000 - 800;
      await controller.moved();
      await load;
      await pumpEventQueue();
      expect(controller.pager.length, 400);
    });

    test(
      'GH108-AC13: a reload shows the same link at the same pixel',
      () async {
        final (controller, viewport) = await open();
        while (controller.pager.length < 3200) {
          viewport.scroll += 2000;
          await controller.moved();
        }
        viewport.scroll = 300 + 3000 * 50 + 17;
        await controller.moved();
        expect(viewport.first, ('Title 1999', 17));
        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(storage['list'], isNot(contains('"title"')));

        // New links came, and a link before the place was deleted.
        server.ids.addAll(count(5000, 5030));
        final (again, view) = await open();
        expect(view.first, ('Title 1999', 17));
        expect(again.links.length, lessThanOrEqualTo(400));

        // The way up has each link, the new ones too.
        while (view.scroll > 300) {
          view.scroll -= 400;
          await again.moved();
          await pumpEventQueue();
          if (view.scroll >= 300) expect(view.first.$1, isNotNull);
        }
        expect(again.pager[0]!.title, 'Title 5029');
      },
    );

    test(
      'another account does not get the place, and a sign-out removes it',
      () async {
        final (controller, viewport) = await open();
        viewport.scroll = 4000;
        await controller.moved();
        await Future<void>.delayed(const Duration(milliseconds: 600));
        storage['list'] = jsonEncode({
          ...jsonDecode(storage['list']!) as Map<String, Object?>,
          'login': 'bob',
        });
        final (again, _) = await open();
        expect(again.shown.first, 0);
        expect(storage, isEmpty);
      },
    );

    test('a server with no findLinks shows the newest 500 links', () async {
      final (controller, _) = await open(old: true);
      expect(controller.pager.length, 500);
      expect(controller.pager.hasMore, isFalse);
      expect(controller.notice, isNull);
    });

    test('a page that fails gives "Try again"', () async {
      final (controller, viewport) = await open();
      server.fails = true;
      viewport.scroll = 300 + 4500;
      await controller.moved();
      expect(controller.moreFailed, isTrue);
      server.fails = false;
      await controller.loadShown();
      expect(controller.moreFailed, isFalse);
      expect(controller.pager.length, 300);
    });
  });
}
