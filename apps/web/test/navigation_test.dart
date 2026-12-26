@TestOn('vm')
library;

import 'dart:async';

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/search.dart';
import 'package:test/test.dart';

import 'app_controller_test.dart' show FakeApi;
import 'passkey_controller_test.dart' show FakePasskeys, FakeAccount;

const alpha = 'session:Alpha & Beta';
const maps = 'session:Maps + cafés';
const alphaQuery = '?tag=session%3AAlpha+%26+Beta';
const mapsQuery = '?tag=session%3AMaps+%2B+caf%C3%A9s';
const filtered = '?q=stations&state=unread';

/// One saved record, also in two groups.
final class _Account extends FakeApi {
  _Account() {
    links = [
      LinkData(
        title: 'Coastal stations',
        normalizedUrl: 'https://map.example/coast',
        url: 'https://map.example/coast',
        savedAt: DateTime.utc(2026, 12, 24),
        tags: const [alpha, maps, 'travel'],
        favorite: false,
        source: 'chromeExtension',
      ),
    ];
  }

  String owner = 'ada';

  @override
  Future<String> me() async {
    await super.me();
    return owner;
  }

  Completer<void>? pause;
  Completer<void>? pauseSearch;

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async {
    final gate = pauseSearch;
    pauseSearch = null;
    if (gate != null) await gate.future;
    final answer = await super.findLinks(query, limit, cursor: cursor);
    return query.text == 'nothing' ? LinkStatePage(states: []) : answer;
  }

  @override
  Future<List<LinkSession>> listSessions(int limit) async {
    calls.add('sessions');
    final gate = pause;
    pause = null;
    if (gate != null) await gate.future;
    return [
      for (final tag in [alpha, maps])
        LinkSession(tag: tag, links: 1, savedAt: links.single.savedAt),
    ];
  }
}

void main() {
  late _Account api;
  late List<String> addresses;
  late AppController app;
  setUp(() {
    api = _Account();
    addresses = [];
    app = AppController(api, go: addresses.add);
  });

  test('GH133-AC1 checks access, then loads only saved links', () async {
    await app.start();
    expect(api.calls, ['me', 'findLinks(100, null)']);
    expect(app.links.single.title, 'Coastal stations');
    expect(addresses, isEmpty);
    await app.showAddress('', '#settings');
    expect(api.calls, [
      'me',
      'findLinks(100, null)',
      'me',
      'listClients',
      'listBackupReports',
    ]);
    expect(app.links.single.title, 'Coastal stations');
  });

  test('GH133-AC2 opens each incoming tag without a main-list read', () async {
    await app.start(search: alphaQuery, fragment: '#sessions');
    expect(api.calls, ['me', 'sessions', 'findLinks(50, null)']);
    await app.showAddress(mapsQuery, '#sessions');
    expect(app.sessions.current?.name, 'Maps + cafés');
    expect(addresses, isEmpty);
    await app.showAddress(mapsQuery, '');
    expect(app.sessions.open, isFalse);
    expect(app.search.tags, [maps]);
    expect(app.results, hasLength(1));
  });

  test(
    'GH133-AC3 restores searches on traversal without writing history',
    () async {
      await app.start(search: filtered);
      await app.showAddress(alphaQuery, '#sessions');
      await app.showAddress('', '#settings');
      expect(app.sessions.open, isFalse);
      await app.showAddress(alphaQuery, '#sessions');
      expect(app.sessions.current?.tag, alpha);
      await app.showAddress(filtered, '');
      expect(app.search.state, SearchState.unread);
      expect(app.search.text, 'stations');
      expect(app.results!.single.title, 'Coastal stations');
      await app.showAddress('?q=second&tag=a&tag=b&article=yes', '');
      expect(app.search.tags, ['a', 'b']);
      expect(app.search.hasArticle, isTrue);
      await app.showAddress('', '');
      expect(app.search.isEmpty, isTrue);
      expect(app.results, isNull);
      expect(addresses, isEmpty);
    },
  );

  test('GH133-AC3 latest address wins over a pending session lookup', () async {
    await app.start();
    final gate = api.pause = Completer<void>();
    final slow = app.showAddress('?tag=session%3Agone', '#sessions');
    final fast = app.showAddress(mapsQuery, '#sessions');
    gate.complete();
    await Future.wait([slow, fast]);
    expect(app.sessions.current?.tag, maps);
    expect(app.notice, isNull);
    expect(addresses, isEmpty);
  });

  test(
    'GH133-AC7 direct membership navigation uses the same saved record',
    () async {
      await app.start(search: filtered);
      final key = app.results!.single.key;
      await app.sessions.openSession(alpha);
      expect(app.sessions.open, isTrue);
      expect(app.sessions.links.single.key, key);
      expect(addresses, ['/$alphaQuery#sessions']);
      await app.sessions.openSession(maps);
      expect(app.sessions.links.single.key, key);
      app.sessions.close();
      expect(addresses.last, '/$filtered');
    },
  );

  test(
    'GH133-AC8 navigation cancels pending actions without a write',
    () async {
      final id = UuidValue.fromString('00000000-0000-4000-8000-000000000001');
      await app.start(fragment: '#settings');
      expect(api.calls, ['me', 'listClients', 'listBackupReports']);
      app.ask(id, ClientAction.revoke);
      app.askDeletePasskey(id);
      await app.showAddress('', '#sessions');
      expect(app.confirming, isNull);
      expect(app.deleting, isNull);
      app.sessions.askRemove(alpha);
      await app.showAddress('', '#settings');
      expect(app.sessions.removing, isNull);
      expect(app.confirming, isNull);
      expect(app.deleting, isNull);
      expect(addresses, isEmpty);
    },
  );

  test('GH133-AC9 an expired account cannot restore private views', () async {
    await app.start(search: filtered);
    api.nextError = const SessionEnded();
    await app.showAddress('', '#settings');
    expect(app.phase, Phase.signedOut);
    expect(app.results, isNull);
    expect(app.links, isEmpty);
    expect(app.login, isEmpty);
    await app.showAddress(alphaQuery, '#sessions');
    expect(app.sessions.open, isFalse);
  });

  for (final query in ['', filtered]) {
    test(
      'GH133-AC9 rechecks access before showing cached links "$query"',
      () async {
        await app.start(search: query);
        await app.visit('/#settings');
        api.meError = const SessionEnded();
        await app.showAddress(query, '');
        expect(app.phase, Phase.signedOut);
        expect(app.links, isEmpty);
        expect(app.results, isNull);
        expect(app.login, isEmpty);
      },
    );
  }

  for (final page in [
    '/#settings',
    '/#sessions',
    '/#archive',
    '/?state=read',
  ]) {
    test('GH133-AC9 guard a new page after an account switch $page', () async {
      await app.start(search: filtered);
      api.calls.clear();
      api.owner = 'another reader';
      await app.visit(page);
      expect(api.calls, ['me']);
      expect(app.phase, Phase.signedOut);
      expect(app.clients, isEmpty);
      expect(app.sessions.open, isFalse);
      expect(app.login, isEmpty);
      expect(app.results, isNull);
    });
  }

  test('GH133-AC9 a changed account cannot see a cached search', () async {
    await app.start(search: filtered);
    await app.visit('/#sessions');
    api.owner = 'another reader';
    await app.showAddress(filtered, '');
    expect(app.phase, Phase.signedOut);
    expect(app.results, isNull);
    expect(app.login, isEmpty);
  });

  test(
    'GH133-AC9 Back while signed out changes the passkey destination',
    () async {
      final guest = FakeAccount();
      final controller = AppController(guest, passkeys: FakePasskeys(guest));
      await controller.start(fragment: '#settings');
      expect(controller.phase, Phase.signedOut);
      await controller.showAddress(filtered, '');
      expect(controller.phase, Phase.signedOut);
      expect(controller.results, isNull);
      await controller.signInWithPasskey();
      expect(controller.destination, Destination.links);
      expect(controller.linksAddress, '/$filtered');
    },
  );

  test('GH133-AC3 retry uses the submitted or cleared search', () async {
    await app.start(search: '?q=first');
    await app.find(
      const WebSearch(text: 'stations', state: SearchState.unread),
    );
    await app.retryPage();
    expect(app.linksAddress, '/$filtered');
    await app.clearSearch();
    await app.retryPage();
    expect(app.linksAddress, '/');
    expect(app.results, isNull);
  });

  test('GH133-AC10 invalid percent escapes cannot prevent sign-in', () async {
    await app.start(search: '?q=%FE%&state=read');
    expect(app.phase, Phase.signedIn);
    expect(app.search.state, SearchState.read);
    expect(app.notice, contains('ignores'));
  });
  test('GH133-AC9 only user choices push. Repairs replace the entry', () async {
    final pushed = <String>[];
    final controller = AppController(api, go: addresses.add, push: pushed.add);
    await controller.start();
    await controller.find(
      const WebSearch(text: 'stations', state: SearchState.unread),
    );
    await controller.sessions.openSession(alpha);
    await controller.visit('/#settings');
    await controller.showAddress('?tag=session%3Agone', '#sessions');
    expect(pushed, ['/$filtered', '/$alphaQuery#sessions', '/#settings']);
    expect(addresses, ['/#sessions']);
  });
  test(
    'GH133-AC3 a delayed new search cannot change the previous result',
    () async {
      await app.start(search: filtered);
      final gate = api.pauseSearch = Completer<void>();
      final slow = app.find(const WebSearch(text: 'nothing'));
      final settings = app.visit('/#settings');
      gate.complete();
      await Future.wait([slow, settings]);
      expect(app.linksAddress, '/$filtered');
      await app.visit(app.linksAddress);
      expect(app.results!.single.title, 'Coastal stations');
    },
  );

  test(
    'GH133-AC8 deleted items cannot return through a cached filter',
    () async {
      api.archived = [...api.links];
      await app.start(search: '?state=archived');
      expect(app.results, hasLength(1));
      await app.openArchive();
      app.askDeleteOne(api.links.single.normalizedUrl);
      await app.confirmDelete();
      expect(api.archived, isEmpty);
      api.links = [];
      await app.visit(app.linksAddress);
      expect(app.search.state, SearchState.archived);
      expect(app.results, isEmpty);
    },
  );
}
