/// The local data source of the demo (GH-147).
library;

import 'dart:convert';

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/address.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/demo/demo_fixture.dart';
import 'package:atode_web/src/demo/demo_store.dart';
import 'package:test/test.dart';

/// The storage of one browser. A new store on it is a reload.
final class _Memory implements DemoStorage {
  String? value;

  @override
  String? read() => value;

  @override
  void write(String text) => value = text;
}

final class _Refused implements DemoStorage {
  @override
  String? read() => throw StateError('refused');

  @override
  void write(String text) => throw StateError('refused');
}

void main() {
  late _Memory storage;
  late DemoAccountApi api;
  final now = DateTime.utc(2027, 1, 2, 12);
  DemoAccountApi reload() => DemoAccountApi(storage, now: () => now);

  setUp(() {
    storage = _Memory();
    api = reload();
  });

  Future<List<LinkData>> find([LinkQuery? query]) async => [
    for (final state in (await api.findLinks(query ?? LinkQuery(), 100)).states)
      state.link,
  ];

  test('GH147-AC2a: the sample links are made up, newest first', () async {
    final links = await find();
    expect(links.length, greaterThan(8));
    for (final link in links) {
      expect(Uri.parse(link.url).host, endsWith('.example'));
    }
    final times = [for (final link in links) link.savedAt];
    expect(times, [...times]..sort((a, b) => b.compareTo(a)));
    expect({
      for (final link in links) link.normalizedUrl,
    }, hasLength(links.length));
    for (final state in ['unread', 'read', 'archived']) {
      expect(links.map((l) => LinkRow(l).state), contains(state));
    }
    expect(await api.listSessions(500), hasLength(greaterThan(1)));
    expect(storage.value, isNull, reason: 'A visit alone stores nothing.');
  });

  test('GH147-AC3a: a saved link is first, also after a reload', () async {
    api.save('  https://new.example/page?utm_source=x ', title: ' New page ');
    api = reload();
    final first = (await find()).first;
    expect(first.title, 'New page');
    expect(first.normalizedUrl, 'https://new.example/page');
    expect(first.source, 'manual');
  });

  test('GH147-AC3a: an address with no scheme gets https', () async {
    api.save('new.example/page');
    expect((await find()).first.url, 'https://new.example/page');
  });

  test('GH147-AC3a: a second save of an address adds no link', () async {
    final before = await find();
    api.save('${before.last.url}#part', title: 'Another title');
    expect(await find(), hasLength(before.length));
    expect((await find()).last.title, before.last.title);
  });

  test('GH147-AC3a: an address that is not http or https is refused', () async {
    for (final bad in ['', '  ', 'javascript:alert(1)', 'ftp://a.example/']) {
      expect(() => api.save(bad), throwsA(isA<ApiRefused>()), reason: bad);
    }
    expect(storage.value, isNull);
  });

  test('GH147-AC3b: read and archived stay after a reload', () async {
    final unread = await find(LinkQuery(read: false, archived: false));
    api
      ..setRead(unread[0].normalizedUrl, true)
      ..setArchived(unread[1].normalizedUrl, true);
    api = reload();
    expect([
      for (final l in await find(LinkQuery(read: true))) l.url,
    ], contains(unread[0].url));
    final archive = await api.archivedPage(null, 500);
    expect(archive.links.first.url, unread[1].url);
    expect(archive.hasMore, isFalse);
    api
      ..setRead(unread[0].normalizedUrl, false)
      ..setArchived(unread[1].normalizedUrl, false);
    expect(
      await find(LinkQuery(read: false, archived: false)),
      hasLength(unread.length),
    );
  });

  test('GH147-AC3b: only an archived link can be deleted', () async {
    final all = await find();
    final live = all.firstWhere((l) => l.archivedAt == null).normalizedUrl;
    final archived = all.firstWhere((l) => l.archivedAt != null).normalizedUrl;
    expect(await api.deleteArchivedLinks([live, archived, 'none']), [archived]);
    api = reload();
    expect(await find(), hasLength(all.length - 1));
  });

  test('GH147-AC3c: a session keeps its new name and its links', () async {
    final session = (await api.listSessions(500)).first;
    expect(await api.renameSession(session.tag, ' Picnic '), session.links);
    api = reload();
    final renamed = (await api.listSessions(500)).first;
    expect(renamed.tag, 'session:Picnic');
    expect(
      await find(LinkQuery(tags: [renamed.tag])),
      hasLength(session.links),
    );

    final other = (await api.listSessions(500)).last;
    expect(api.renameSession(other.tag, 'Picnic'), throwsA(isA<ApiRefused>()));
    expect(api.renameSession(other.tag, 'a' * 101), throwsA(isA<ApiRefused>()));
    final count = (await find()).length;
    expect(await api.removeSession(renamed.tag), session.links);
    expect(api.removeSession(renamed.tag), throwsA(isA<ApiRefused>()));
    expect(await find(), hasLength(count));
  });

  test('GH147-AC3d: a reset gives the sample links again', () async {
    final before = [for (final l in await find()) l.toJson()];
    api.save('https://new.example/');
    api.reset();
    expect([for (final l in await find()) l.toJson()], before);
    api = reload();
    expect([for (final l in await find()) l.toJson()], before);
  });

  test('GH147-AC3e: a refused storage keeps the changes in memory', () async {
    api = DemoAccountApi(_Refused(), now: () => now);
    api.save('https://new.example/');
    expect((await find()).first.url, 'https://new.example/');
    expect(await find(), hasLength(demoLinks().length + 1));
  });

  test(
    'GH147-AC3e: a stored text that is not valid gives the sample',
    () async {
      for (final bad in [
        '',
        '{',
        '[]',
        '{"version":2,"links":[],"revoked":[]}',
        '{"version":1,"links":[{"url":1}],"revoked":[]}',
        '{"version":1,"links":null}',
      ]) {
        storage.value = bad;
        api = reload();
        expect(await find(), hasLength(demoLinks().length), reason: bad);
      }
    },
  );

  test('GH147-AC2a: the search works as on the server', () async {
    final all = await find();
    final some = all.first;
    Future<List<String>> urls(LinkQuery q) async => [
      for (final link in await find(q)) link.url,
    ];
    expect(
      await urls(LinkQuery(text: some.title.toUpperCase())),
      contains(some.url),
    );
    expect(await urls(LinkQuery(text: 'no-such-word')), isEmpty);
    expect(await urls(LinkQuery(source: 'goodLinks')), isNotEmpty);
    expect(await urls(LinkQuery(savedFrom: some.savedAt)), [some.url]);
    expect(
      await urls(LinkQuery(savedBefore: some.savedAt)),
      hasLength(all.length - 1),
    );
    final article = await urls(LinkQuery(hasArticle: true));
    expect(article, isEmpty);
    final attributes = jsonEncode({
      'goodlinks': {
        'fields': {'author': 'Ada Example'},
      },
    });
    expect(await urls(LinkQuery(attributes: attributes)), hasLength(1));
    expect(await urls(LinkQuery(attributes: '{"none":1}')), isEmpty);
  });

  test('GH147-AC2a: the pages of a search join with no gap', () async {
    final all = await find();
    final read = <LinkData>[];
    String? cursor;
    do {
      final page = await api.findLinks(LinkQuery(), 3, cursor: cursor);
      expect(page.states.length, lessThanOrEqualTo(3));
      read.addAll(page.states.map((state) => state.link));
      cursor = page.cursor;
    } while (cursor != null);
    expect([for (final l in read) l.url], [for (final l in all) l.url]);
  });

  test('GH147-AC3b: a sample device can be revoked, and none added', () async {
    final device = (await api.listClients()).first;
    await api.revokeClient(device.id);
    api = reload();
    expect((await api.listClients()).first.revokedAt, isNotNull);
    expect([
      for (final report in await api.listBackupReports()) report.clientId,
    ], isNot(contains(device.id)));
    expect(api.createClient('Phone'), throwsA(isA<ApiRefused>()));
    expect(api.rotateToken(device.id), throwsA(isA<ApiRefused>()));
  });

  group('the base path', () {
    test('GH147-AC4b: the real app keeps its addresses', () {
      final app = AppController(api);
      for (final address in ['/', '/#sessions', '/?q=a#archive']) {
        expect(app.href(address), address);
      }
    });

    test('GH147-AC4a: the demo puts its base before each address', () {
      final app = AppController(api, base: '/projects/atode/demo/');
      expect(app.href('/'), '/projects/atode/demo/');
      expect(app.href('/?q=a#sessions'), '/projects/atode/demo/?q=a#sessions');
    });

    test('GH147-AC4a: the base is the folder of the page', () {
      expect(baseOf('/projects/atode/demo/'), '/projects/atode/demo/');
      expect(
        baseOf('/projects/atode/demo/index.html'),
        '/projects/atode/demo/',
      );
      expect(baseOf('/'), '/');
    });
  });

  group('a change on the page', () {
    late AppController app;

    setUp(() async {
      app = AppController(api);
      await app.start();
    });

    test('shows in the main list and stays on the page', () async {
      final loading = <bool>[];
      app.onChange = () => loading.add(app.loadingPage);
      await app.change(() => api.save('https://new.example/', title: 'New'));
      expect(app.links.first.title, 'New');
      expect(loading, isNot(contains(true)));
      expect(app.busy, isFalse);
    });

    test('shows in the results of a search', () async {
      await app.visit('/?state=unread');
      final row = app.results!.first;
      await app.change(() => api.setRead(row.key, true));
      expect(app.results!.map((r) => r.key), isNot(contains(row.key)));
    });

    test('shows in an open session', () async {
      await app.sessions.openSession((await api.listSessions(1)).single.tag);
      final row = app.sessions.links.firstWhere((r) => r.state == 'unread');
      await app.change(() => api.setRead(row.key, true));
      expect(
        app.sessions.links.firstWhere((r) => r.key == row.key).state,
        'read',
      );
      expect(app.sessions.current, isNotNull);
    });

    test('shows the reason of a refusal', () async {
      await app.change(() => api.save('nothing to see'));
      expect(app.notice, contains('address'));
      expect(app.phase, Phase.signedIn);
    });

    test('works in the archive', () async {
      await app.openArchive();
      final row = app.archived!.first;
      await app.change(() => api.setArchived(row.key, false));
      expect(app.archived!.map((r) => r.key), isNot(contains(row.key)));
    });
  });
}
