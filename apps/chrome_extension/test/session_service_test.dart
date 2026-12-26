import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

final class RecordingBadge implements Badge {
  final shown = <String>[];

  @override
  Future<void> show(int tabId, String text) async => shown.add('$tabId $text');
}

void main() {
  late FakeRemote remote;
  late FixedSettings store;
  late FakeTabs tabs;
  late RecordingBadge badge;
  late SessionService service;
  late List<Duration> waits;
  late TabOptionsStore options;

  // A local time, as the person reads it.
  final now = DateTime(2026, 12, 19, 14, 32, 5);

  setUp(() {
    remote = FakeRemote();
    store = FixedSettings(settings);
    tabs = FakeTabs();
    badge = RecordingBadge();
    waits = [];
    options = TabOptionsStore(FakeStorageArea());
    service = SessionService(
      settings: store,
      open: (_) => (links: remote, close: () {}),
      tabs: tabs,
      badge: badge,
      options: options,
      clock: () => now,
      delay: (wait) async => waits.add(wait),
    );
  });

  /// A save with the default options: it closes the saved tabs.
  Future<SessionSaved> saveAll({String name = ''}) =>
      service.save(windowId: 1, name: name);

  /// A save with the option that keeps the tabs open.
  Future<SessionSaved> saveKeeping({String name = ''}) async {
    await options.write((
      clickSavesAll: false,
      keepTabs: true,
      closePinned: false,
    ));
    return service.save(windowId: 1, name: name);
  }

  String opened(String tag) =>
      'open https://atode.example/?tag=${Uri.encodeQueryComponent(tag)}'
      '#sessions';

  List<BrowserTab> pages(int count) => [
    for (var i = 1; i <= count; i++) tab(i, 'https://example.com/$i'),
  ];

  LinkState stored(String url) => remote.states[normalizeUrl(url)]!;

  group('save', () {
    test('GH109-AC1: each tab becomes a link with one session tag, and the '
        'tabs stay open', () async {
      tabs.tabs = pages(3);
      final result = await saveKeeping();
      expect(result.saved, 3);
      expect(result.failed, 0);
      expect(result.error, isNull);
      expect(remote.states, hasLength(3));
      for (final state in remote.states.values) {
        expect(state.link.tags, [result.tag]);
        expect(state.link.source, LinkSource.chromeExtension);
      }
      expect(stored('https://example.com/1').link.title, 'Tab 1');
      expect(tabs.events, isEmpty);
      expect(remote.calls, ['saveAll 3']);
    });

    test('GH109-AC2: the name becomes the tag, and the default is the local '
        'time', () {
      expect(sessionTag('', now), 'session:2026-12-19-143205');
      expect(sessionTag('  Taxes \n 2026 ', now), 'session:Taxes 2026');
      expect(sessionTag('session:Taxes', now), 'session:Taxes');
      expect(sessionTag('session: ', now), 'session:2026-12-19-143205');
      expect(sessionTag('x' * 300, now), 'session:${'x' * 100}');
    });

    test('GH109-AC3: a link that exists gains the tag and keeps its '
        'data', () async {
      final at = DateTime.utc(2026, 12, 1);
      final before = LinkState(
        link: Link(
          url: 'https://example.com/1',
          normalizedUrl: 'https://example.com/1',
          title: 'My title',
          savedAt: at,
          source: LinkSource.goodLinks,
          tags: const ['keep'],
          favorite: true,
          readAt: later,
          archivedAt: later,
          customAttributes: const {
            'goodlinks': {
              'source': 'goodlinks',
              'fields': {'id': 'x'},
            },
          },
        ),
        readChangedAt: later,
        archivedChangedAt: later,
        tagsChangedAt: at,
        favoriteChangedAt: later,
        attributesChangedAt: later,
      );
      remote.states[before.key] = before;
      tabs.tabs = pages(1);

      final result = await saveKeeping(name: 'Work');
      expect(result.saved, 1);
      final after = stored('https://example.com/1');
      expect(after.link.tags, ['keep', 'session:Work']);
      expect(
        after,
        before.copyWith(
          link: before.link.copyWith(tags: ['keep', 'session:Work']),
          tagsChangedAt: now.toUtc(),
        ),
      );
      expect(remote.states, hasLength(1));

      // A second save of the same session changes nothing.
      await saveKeeping(name: 'Work');
      expect(stored('https://example.com/1'), after);
    });

    test('GH109-AC4: pages that cannot be links are skipped, and a Web Store '
        'page is saved', () async {
      tabs.tabs = [
        tab(1, 'chrome://settings/'),
        tab(2, 'file:///tmp/a.html'),
        tab(3, 'about:blank'),
        tab(4, 'chrome-extension://abc/index.html'),
        tab(5, ''),
        tab(6, 'https://chromewebstore.google.com/detail/abc'),
      ];
      final result = await saveAll();
      expect(result.skipped, 5);
      expect(result.saved, 1);
      expect(tabs.events, [opened(result.tag), 'wait 99', 'close 6']);
    });

    test('two tabs of one page give one link, and both are saved', () async {
      tabs.tabs = [
        tab(1, 'https://example.com/a'),
        tab(2, 'https://example.com/a?utm_source=x'),
        tab(3, 'https://example.com/b'),
      ];
      final result = await saveAll();
      expect(result.saved, 3);
      expect(remote.states, hasLength(2));
      expect(tabs.events, [opened(result.tag), 'wait 99', 'close 1,2,3']);
    });

    test('GH109-AC5: 250 tabs take 3 calls', () async {
      tabs.tabs = pages(250);
      final result = await saveKeeping();
      expect(result.saved, 250);
      expect(remote.calls, ['saveAll 100', 'saveAll 100', 'saveAll 50']);
      expect(waits, isEmpty);
    });

    test('GH109-AC5: a call has at most 256 KiB, and a long run waits '
        'between calls', () async {
      tabs.tabs = [
        for (var i = 0; i < 24; i++)
          tab(i, 'https://example.com/$i?q=${'x' * 50000}'),
      ];
      await saveKeeping();
      expect(remote.calls, List.filled(12, 'saveAll 2'));
      expect(waits, hasLength(2));
      final bytes = utf8.encode(
        jsonEncode([
          for (final state in remote.states.values.take(2)) state.link.toJson(),
        ]),
      );
      expect(bytes.length, lessThanOrEqualTo(256 * 1024));
    });

    test('GH109-AC6, AC7: no answer stops the run, and only the saved tabs '
        'close', () async {
      tabs.tabs = pages(250);
      remote.failAfterSaves = 1;
      final result = await saveAll(name: 'A');
      expect(result.saved, 100);
      expect(result.failed, 150);
      expect(result.closed, 100);
      expect(result.error, contains('did not answer'));
      expect(remote.calls, ['saveAll 100', 'saveAll 100']);
      expect(tabs.tabs.first.id, 101);
      expect(tabs.tabs, hasLength(150));

      // The same name saves the rest, with no duplicate.
      remote.failAfterSaves = null;
      final second = await saveAll(name: 'A');
      expect(second.saved, 150);
      expect(remote.states, hasLength(250));
    });

    test('GH109-AC7: a full account stops the run with the message of the '
        'server', () async {
      tabs.tabs = pages(250);
      remote
        ..failAfterSaves = 1
        ..saveError = const RemoteRefusal('The account is full.', later: true);
      final result = await saveKeeping();
      expect(result.failed, 150);
      expect(result.error, 'The account is full.');
      expect(remote.calls, hasLength(2));
    });

    test('GH109-AC7: another refusal fails only its batch', () async {
      tabs.tabs = pages(150);
      remote
        ..failAfterSaves = 0
        ..saveError = const RemoteRefusal('Link 3 is not valid.');
      remote.afterSave = null;
      final result = await saveAll();
      expect(result.failed, 150);
      expect(remote.calls, ['saveAll 100', 'saveAll 50']);
      expect(tabs.events, isEmpty);
    });

    test('GH109-AC7: when the tag call has no answer, the new links are '
        'saved and the others are not', () async {
      tabs.tabs = pages(2);
      remote
        ..states[state('1').key] = state('1')
        ..failAfterUpdates = 0;
      final result = await saveAll();
      expect(result.saved, 1);
      expect(result.failed, 1);
      expect(tabs.tabs.single.id, 1);
    });

    test('GH109-AC6: a tab that moved stays open', () async {
      tabs.tabs = pages(2);
      remote.afterSave = () =>
          tabs.tabs = [tabs.tabs.first, tab(2, 'https://example.com/moved')];
      final moved = await saveAll();
      expect(moved.closed, 1);
      expect(tabs.events.last, 'close 1');
      expect(tabs.tabs.single.url, 'https://example.com/moved');
    });

    test('GH109-AC15: the session page opens before the tabs close, and no '
        'tab closes when it cannot open', () async {
      tabs.tabs = pages(2);
      final result = await saveAll(name: 'A');
      expect(result.closed, 2);
      expect(tabs.events, [opened('session:A'), 'wait 99', 'close 1,2']);

      tabs
        ..events.clear()
        ..tabs = pages(2)
        ..openError = StateError('no');
      final failed = await saveAll(name: 'A');
      expect(failed.closed, 0);
      expect(failed.saved, 2);
      expect(failed.error, isNotNull);
      expect(tabs.events, isEmpty);
    });

    test('GH109-AC15: the Atode tab of the window shows the session. It is '
        'not saved and stays open', () async {
      tabs.tabs = [tab(7, 'https://atode.example/?q=a'), ...pages(2)];
      final result = await saveAll(name: 'A');
      expect(result.saved, 2);
      expect(result.skipped, 0);
      expect(remote.states, hasLength(2));
      expect(tabs.events, [
        'show 7 https://atode.example/?tag=session%3AA#sessions',
        'wait 7',
        'close 1,2',
      ]);
    });

    test('GH109-AC25: no tab closes when the server shows no web app, and '
        'the links stay saved', () async {
      for (final open in [
        pages(2),
        [tab(7, 'https://atode.example/'), ...pages(2)],
      ]) {
        tabs
          ..events.clear()
          ..tabs = open
          ..appLoads = false;
        final result = await saveAll(name: 'A');
        expect(result.saved, 2);
        expect(result.failed, 0);
        expect(result.closed, 0);
        expect(result.error, contains('so the tabs stay open'));
        expect(tabs.events, isNot(contains(startsWith('close'))));
        expect(tabs.tabs, open);
        expect(tabs.warnings.last, result.error);
      }
    });

    test('GH109-AC16: pinned tabs are saved and stay open, unless the option '
        'closes them', () async {
      final window = [
        tab(1, 'https://example.com/1', pinned: true),
        tab(2, 'https://example.com/2'),
      ];
      tabs.tabs = window;
      final result = await saveAll();
      expect(result.saved, 2);
      expect(result.closed, 1);
      expect(tabs.events.last, 'close 2');

      tabs.tabs = window;
      await options.write((
        clickSavesAll: false,
        keepTabs: false,
        closePinned: true,
      ));
      await saveAll();
      expect(tabs.events.last, 'close 1,2');
    });

    test('a second click while a window is saved joins the first '
        'save', () async {
      tabs.tabs = pages(2);
      final results = await Future.wait([saveAll(), saveAll()]);
      expect(results.first, results.last);
      expect(remote.calls, ['saveAll 2']);
      // After it ends, the window can be saved again.
      tabs.tabs = pages(2);
      await saveKeeping();
      expect(remote.calls, hasLength(greaterThan(1)));
    });

    test('GH109-AC7: the toolbar button has the reason of a failure until a '
        'good save', () async {
      tabs.tabs = pages(2);
      remote.down = true;
      await saveAll();
      expect(
        tabs.warnings.single,
        '2 tabs are not saved and stay open. ${const NoAnswer()}',
      );
      remote.down = false;
      await saveAll();
      expect(tabs.warnings.last, isNull);
    });

    test('GH109-AC8: the tag goes on again when another device changed the '
        'tags', () async {
      final key = state('1').key;
      remote.states[key] = state('1');
      tabs.tabs = pages(1);
      // The other device has a clock that is after ours.
      remote.afterSave = () =>
          remote.states[key] = remote.states[key]!.copyWith(
            link: remote.states[key]!.link.copyWith(tags: ['other']),
            tagsChangedAt: now.toUtc().add(const Duration(minutes: 1)),
          );
      final result = await saveKeeping(name: 'A');
      expect(result.saved, 1);
      expect(remote.states[key]!.link.tags, ['other', 'session:A']);
      expect(remote.calls, ['saveAll 1', 'update 1', 'update 1']);
    });

    test('GH109-AC8: a link that another device deleted is not '
        'saved', () async {
      final key = state('1').key;
      remote.states[key] = state('1');
      tabs.tabs = pages(1);
      remote.afterSave = () => remote.states[key] = remote.states[key]!
          .copyWith(deletedAt: now.toUtc());
      final result = await saveAll();
      expect(result.saved, 0);
      expect(result.failed, 1);
      expect(result.error, isNotNull);
      expect(tabs.events, isEmpty);
    });

    test('GH109-AC12: with no server, nothing is saved and no tab '
        'closes', () async {
      store.value = null;
      tabs.tabs = pages(2);
      final result = await saveAll();
      expect(result.failed, 2);
      expect(result.error, contains('Sign in'));
      expect(tabs.events, isEmpty);
      expect(remote.calls, isEmpty);
    });

    test('the badge of the active tab shows the result', () async {
      tabs.tabs = [tab(4, 'https://example.com/4', active: true)];
      await saveKeeping();
      remote.down = true;
      await saveKeeping();
      expect(badge.shown, ['4 ✓', '4 !']);
    });
  });

  group('sessions', () {
    void add(String path, List<String> tags, int minute, {bool old = false}) {
      final at = saved.add(Duration(minutes: minute));
      final one = LinkState.created(link(path, at: at).copyWith(tags: tags));
      remote.states[one.key] = old
          ? one.copyWith(link: one.link.archive(at), archivedChangedAt: at)
          : one;
    }

    test('GH109-AC9: lists each session with its count, newest '
        'first', () async {
      add('a', ['session:Old'], 1);
      add('b', ['session:New', 'other'], 5);
      add('c', ['session:New', 'session:Old'], 4, old: true);
      add('session', ['mysession:x'], 9);
      final list = await service.sessions();
      expect(list.sessions, [
        (tag: 'session:New', count: 2),
        (tag: 'session:Old', count: 2),
      ]);
      expect(list.complete, isTrue);
      expect(list.error, isNull);
    });

    test('GH109-AC9: reads at most 10 pages, and says that the list is '
        'partial', () async {
      for (var i = 0; i < 1001; i++) {
        add('p$i', ['session:Big'], i);
      }
      final list = await service.sessions();
      expect(list.sessions.single.count, 1000);
      expect(list.complete, isFalse);
      expect(remote.calls, hasLength(10));
    });

    test('GH109-AC9: an error comes as a message', () async {
      remote.down = true;
      expect((await service.sessions()).error, contains('did not answer'));
      store.value = null;
      expect((await service.sessions()).error, contains('Sign in'));
    });

    test('GH109-AC10: opens each link of the session in one '
        'window', () async {
      for (var i = 0; i < 150; i++) {
        add('p$i', ['session:A'], 200 - i, old: i == 3);
      }
      add('other', ['session:B'], 300);
      final result = await service.open('session:A');
      expect(result.opened, 150);
      expect(tabs.windows.single, [
        for (var i = 0; i < 150; i++) 'https://example.com/p$i',
      ]);
    });

    test('GH109-AC10: opens in the order of the tabs, and opens nothing after '
        'an error', () async {
      tabs.tabs = pages(5);
      final result = await saveKeeping();
      await service.open(result.tag);
      expect(tabs.windows.single, [for (final one in pages(5)) one.url]);
      remote.down = true;
      final failed = await service.open(result.tag);
      expect(failed.opened, 0);
      expect(failed.error, isNotNull);
      expect(tabs.windows, hasLength(1));
    });
  });

  group('web app', () {
    test('GH109-AC13: opens the sessions page of the server in a new '
        'tab', () async {
      await service.openWeb();
      expect(tabs.asked, ['https://atode.example/']);
      expect(tabs.events, ['open https://atode.example/#sessions']);
    });

    test('GH109-AC13: shows the Atode tab that is open, and not another page '
        'of the server', () async {
      tabs.tabs = [
        tab(1, 'https://atode.example.org/'),
        tab(2, 'https://atode.example/privacy'),
        tab(3, 'https://atode.example/?q=a#x'),
      ];
      await service.openWeb();
      expect(tabs.events, ['show 3 https://atode.example/#sessions']);
    });

    test('GH109-AC14: the address of a session has its tag', () async {
      await service.openWeb(tag: 'session:Taxes & 2026 #1');
      expect(tabs.events, [
        'open https://atode.example/'
            '?tag=session%3ATaxes+%26+2026+%231#sessions',
      ]);
    });

    test('GH109-AC13: with no sign-in, opens the default server', () async {
      store.value = null;
      await service.openWeb();
      expect(tabs.events, ['open https://atode.nakamadevs.com/#sessions']);
    });

    test('the worker answers openWeb', () async {
      final links = LinkService(
        settings: store,
        open: (_) => (links: remote, close: () {}),
        area: FakeStorageArea(),
      );
      final commands = WorkerCommands(
        links,
        TabSaver(links.save, badge),
        sessions: service,
      );
      expect(await commands.handle({'type': 'openWeb', 'tag': 'session:A'}), {
        'ok': true,
      });
      expect(tabs.events.single, contains('?tag=session%3AA#sessions'));
    });
  });

  test('a tab on its way to a page counts with the new address', () {
    expect(
      browserTabFromJson({
        'id': 3,
        'url': 'https://example.com/old',
        'pendingUrl': 'https://example.com/new',
        'title': 'Old',
        'active': true,
        'pinned': true,
        'windowId': 8,
      }),
      (
        id: 3,
        windowId: 8,
        url: 'https://example.com/new',
        title: '',
        active: true,
        pinned: true,
      ),
    );
    expect(
      browserTabFromJson({
        'id': 3,
        'windowId': 8,
        'url': 'https://a.example/',
        'title': 'A',
      }),
      (
        id: 3,
        windowId: 8,
        url: 'https://a.example/',
        title: 'A',
        active: false,
        pinned: false,
      ),
    );
    expect(browserTabFromJson({'url': 'https://a.example/'}), isNull);
  });

  test('GH109-AC25: only the loaded page of the web app counts', () {
    const url = 'https://atode.example/?tag=session%3AA#sessions';
    bool? loaded(Map<String, Object?> change) => webAppLoaded({
      'status': 'complete',
      'url': url,
      'title': 'Atode',
      ...change,
    }, url);

    expect(loaded({}), isTrue);
    // A change after the # is still the same page.
    expect(loaded({'url': url.split('#').first}), isTrue);
    // Still on its way.
    expect(loaded({'status': 'loading'}), isNull);
    expect(loaded({'pendingUrl': url}), isNull);
    // An error page of Chrome or of the server, and another page.
    expect(loaded({'title': 'atode.example'}), isFalse);
    expect(loaded({'title': ''}), isFalse);
    expect(loaded({'url': 'https://atode.example/login'}), isFalse);
    expect(loaded({'url': 'https://atode.example/'}), isFalse);
  });

  test('the worker answers the session messages', () async {
    final links = LinkService(
      settings: store,
      open: (_) => (links: remote, close: () {}),
      area: FakeStorageArea(),
    );
    final commands = WorkerCommands(
      links,
      TabSaver(links.save, badge),
      sessions: service,
    );
    tabs.tabs = pages(2);
    expect(
      await commands.handle({
        'type': 'saveSession',
        'windowId': 1,
        'name': 'A',
      }),
      {
        'tag': 'session:A',
        'saved': 2,
        'skipped': 0,
        'failed': 0,
        'closed': 2,
        'error': null,
      },
    );
    expect(await commands.handle({'type': 'sessions'}), {
      'sessions': [
        {'tag': 'session:A', 'count': 2},
      ],
      'complete': true,
      'error': null,
    });
    expect(await commands.handle({'type': 'openSession', 'tag': 'session:A'}), {
      'opened': 2,
      'error': null,
    });
    expect(await commands.handle({'type': 'saveSession'}), contains('error'));
  });

  group('GH133-AC14: a window with a pinned tab, a saved URL, and a tab that '
      'changes', () {
    late LinkState before;
    late Map<String, Future<void> Function()> routes;

    setUp(() {
      final links = LinkService(
        settings: store,
        open: (_) => (links: remote, close: () {}),
        area: FakeStorageArea(),
      );
      final saver = TabSaver(links.save, badge);
      final toolbar = ToolbarActions(
        options: options,
        saver: saver,
        sessions: service,
        showPopup: (_) async {},
      );
      final commands = WorkerCommands(links, saver, sessions: service);
      before = LinkState.created(
        Link.capture(
          url: 'https://example.com/2',
          title: 'My title',
          savedAt: DateTime.utc(2026, 12),
          source: LinkSource.chromeExtension,
        ),
      );
      remote.states[before.key] = before;
      tabs.tabs = [
        tab(1, 'https://example.com/1', pinned: true),
        tab(2, 'https://example.com/2'),
        tab(3, 'https://example.com/3'),
      ];
      // The third tab goes to another page while the save runs.
      remote.afterSave = () => tabs.tabs = [
        ...tabs.tabs.take(2),
        tab(3, 'https://example.com/moved'),
      ];
      routes = {
        'the popup': () =>
            commands.handle({'type': 'saveSession', 'windowId': 1, 'name': ''}),
        'the shortcut': () =>
            toolbar.run(ToolbarActions.saveAllTabs, tabs.tabs.first),
      };
    });

    for (final route in ['the popup', 'the shortcut']) {
      test('$route opens the session and closes only the safe tab', () async {
        await routes[route]!();
        const name = 'session:2026-12-19-143205';
        expect(tabs.events, [opened(name), 'wait 99', 'close 2']);
        expect([for (final tab in tabs.tabs) tab.id], [1, 3]);
        expect(remote.states, hasLength(3));
        final link = stored('https://example.com/2').link;
        expect(link.title, 'My title');
        expect(link.savedAt, before.link.savedAt);
        expect(link.tags, [name]);
      });

      test('$route closes no tab when the web app does not load', () async {
        tabs.appLoads = false;
        await routes[route]!();
        expect(tabs.events, isNot(contains(startsWith('close'))));
        expect(tabs.tabs, hasLength(3));
        expect(remote.states, hasLength(3));
      });
    }
  });
}
