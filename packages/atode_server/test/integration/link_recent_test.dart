/// GH-77 Part 4: `link.recent` and `link.search` for a client token
/// (GH77-AC29 to AC34), over HTTP.
@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/links/client_versions.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

const build = 'chrome-extension/0.13.0';
final start = DateTime.utc(2026, 12, 1);

/// Link [index], saved [index] minutes after [start].
Link link(int index, {String word = 'page'}) => Link.capture(
  url: 'https://example.com/$word-${index.toString().padLeft(3, '0')}',
  title: 'The $word $index',
  savedAt: start.add(Duration(minutes: index)),
  source: LinkSource.chromeExtension,
);

LinkStateData data(LinkState state) => LinkStateData(
  link: LinkData(
    url: state.link.url,
    normalizedUrl: state.link.normalizedUrl,
    title: state.link.title,
    savedAt: state.link.savedAt,
    tags: state.link.tags,
    favorite: state.link.favorite,
    readAt: state.link.readAt,
    archivedAt: state.link.archivedAt,
    source: state.link.source.name,
    customAttributes: state.link.customAttributesJson,
  ),
  readChangedAt: state.readChangedAt,
  archivedChangedAt: state.archivedChangedAt,
  tagsChangedAt: state.tagsChangedAt,
  favoriteChangedAt: state.favoriteChangedAt,
  attributesChangedAt: state.attributesChangedAt,
  deletedAt: state.deletedAt,
);

void main() {
  late Serverpod pod;
  late Client client;
  late ClientVersions before;
  final later = start.add(const Duration(days: 1));

  /// Every page of [call], which gets the cursor of the page before.
  Future<List<LinkStatePage>> pages(
    Future<LinkStatePage> Function(String? cursor) call,
  ) async {
    final all = <LinkStatePage>[];
    String? cursor;
    do {
      all.add(await call(cursor));
      cursor = all.last.cursor;
    } while (cursor != null && all.length < 10);
    return all;
  }

  setUpAll(() async {
    before = ClientVersions.current;
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        minClientVersionsVariable: 'chrome-extension=0.13.0',
      },
    );
    await resetAccounts(pod);
    final session = await pod.createSession();
    late String token;
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 7729,
        githubLogin: 'user7729',
      );
      token = (await accounts.createClient(account.id!, 'GH-77 test')).token;
    } finally {
      await session.close();
    }
    client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);

    // 120 live links; 7 of them have "dart" in the title or the URL.
    final live = [
      for (var i = 0; i < 120; i++)
        link(i, word: i % 20 == 3 ? 'Dart' : 'page'),
      link(200, word: 'dart'),
    ]..removeAt(0);
    for (var i = 0; i < live.length; i += 100) {
      await client.link.update([
        for (final one in live.skip(i).take(100)) data(LinkState.created(one)),
      ]);
    }
    // 3 archived links, one with "dart", and 2 deleted links.
    await client.link.update([
      for (final i in [300, 301, 302])
        data(
          LinkState.created(link(i, word: i == 300 ? 'dart' : 'old')).copyWith(
            link: link(i, word: i == 300 ? 'dart' : 'old').archive(later),
            archivedChangedAt: later,
          ),
        ),
      for (final i in [400, 401])
        data(LinkState.created(link(i)).copyWith(deletedAt: later)),
    ]);
  });

  tearDownAll(() async {
    client.close();
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    ClientVersions.current = before;
  });

  test('GH77-AC29 link.recent gives the newest links in pages', () async {
    final all = await pages(
      (cursor) => client.link.recent(50, cursor: cursor, build: build),
    );
    expect([for (final page in all) page.states.length], [50, 50, 20]);
    final states = [for (final page in all) ...page.states];
    expect(states.first.link.url, 'https://example.com/dart-200');
    expect(states.last.link.url, 'https://example.com/page-001');
    final sorted = [...states]
      ..sort((a, b) {
        final bySaved = b.link.savedAt.compareTo(a.link.savedAt);
        return bySaved != 0
            ? bySaved
            : a.link.normalizedUrl.compareTo(b.link.normalizedUrl);
      });
    expect(
      [for (final state in states) state.link.url],
      [for (final state in sorted) state.link.url],
    );
    expect({for (final state in states) state.link.url}, hasLength(120));
    expect(states.where((s) => s.link.archivedAt != null), isEmpty);
    expect(states.where((s) => s.deletedAt != null), isEmpty);
    expect(all.last.cursor, isNull);
  });

  test('GH77-AC30 a page has the clocks and no customAttributes', () async {
    final one = link(500);
    final read = start.add(const Duration(days: 2));
    await client.link.update([
      data(
        LinkState.created(
          one
              .copyWith(
                customAttributes: {
                  'goodlinks': {'summary': 'A long text.'},
                },
              )
              .markRead(read),
        ).copyWith(readChangedAt: read, attributesChangedAt: read),
      ),
    ]);
    final page = await client.link.recent(1, build: build);
    final state = page.states.single;
    expect(state.link.url, one.url);
    expect(state.link.readAt, read);
    expect(state.readChangedAt, read);
    expect(state.attributesChangedAt, read);
    expect(state.link.customAttributes, isNull);
  });

  test(
    'GH77-AC34 a change sent back from a page keeps the attributes',
    () async {
      final page = await client.link.recent(1, build: build);
      final state = page.states.single;
      final unread = start.add(const Duration(days: 3));
      final merged = await client.link.update([
        state
          ..link.readAt = null
          ..readChangedAt = unread,
      ]);
      expect(merged.single.link.readAt, isNull);
      expect(
        merged.single.link.customAttributes,
        '{"goodlinks":{"summary":"A long text."}}',
      );
    },
  );

  test('GH77-AC31 a bad recent or search request is refused', () async {
    for (final limit in [0, 101]) {
      await expectLater(
        client.link.recent(limit, build: build),
        throwsA(isA<InvalidListRequest>()),
      );
      await expectLater(
        client.link.search('dart', limit, build: build),
        throwsA(isA<InvalidListRequest>()),
      );
    }
    await expectLater(
      client.link.recent(10, cursor: 'not-a-cursor', build: build),
      throwsA(isA<InvalidListRequest>()),
    );
    await expectLater(
      client.link.search('dart', 10, cursor: 'bm8=', build: build),
      throwsA(isA<InvalidListRequest>()),
    );
  });

  test('GH77-AC32 link.search reads titles and URLs in pages', () async {
    final all = await pages(
      (cursor) => client.link.search('DART', 5, cursor: cursor, build: build),
    );
    expect([for (final page in all) page.states.length], [5, 2]);
    final urls = [
      for (final page in all)
        for (final state in page.states) state.link.url,
    ];
    expect(urls, [
      'https://example.com/dart-200',
      'https://example.com/Dart-103',
      'https://example.com/Dart-083',
      'https://example.com/Dart-063',
      'https://example.com/Dart-043',
      'https://example.com/Dart-023',
      'https://example.com/Dart-003',
    ]);
    expect(all.last.cursor, isNull);
    // Each word must be in the link.
    final two = await client.link.search('dart 083', 5, build: build);
    expect(two.states.single.link.url, 'https://example.com/Dart-083');
    final none = await client.link.search('  ', 5, build: build);
    expect(none.states, isEmpty);
    expect(none.cursor, isNull);
  });

  test('GH77-AC32 the search takes the words as text, with the letter case '
      'rule of Dart', () async {
    Link titled(int index, String title) => Link.capture(
      url: 'https://example.com/special-$index',
      title: title,
      savedAt: start.add(Duration(days: 10, minutes: index)),
      source: LinkSource.manual,
    );
    await client.link.update([
      data(LinkState.created(titled(1, 'C++ notes (2nd ed.) [draft]'))),
      data(LinkState.created(titled(2, 'Cxx notes'))),
      // The Kelvin sign and the capital I with a dot have a lower case
      // form with an ASCII letter in Dart.
      data(LinkState.created(titled(3, '300 \u212A water'))),
      data(LinkState.created(titled(4, '\u0130stanbul guide'))),
      data(LinkState.created(titled(5, 'ÉCOLE Zürich'))),
    ]);
    Future<List<String>> found(String query) async => [
      for (final state in (await client.link.search(
        query,
        10,
        build: build,
      )).states)
        state.link.url.replaceFirst('https://example.com/special-', ''),
    ];
    expect(await found('c++'), ['1']);
    expect(await found('(2nd ed.)'), ['1']);
    expect(await found('[draft]'), ['1']);
    expect(await found('c.. notes'), isEmpty);
    expect(await found(r'c\S+'), isEmpty);
    expect(await found('300 k'), ['3']);
    expect(await found('i'), contains('4'));
    expect(await found('école zürich'), ['5']);
    expect(await found('%'), isEmpty);
    expect(await found('special_1'), isEmpty);
  });

  test('GH77-AC33 the new methods have the build check', () async {
    for (final old in [null, 'chrome-extension/0.12.0']) {
      await expectLater(
        client.link.recent(5, build: old),
        throwsA(isA<ClientUpdateRequired>()),
      );
      await expectLater(
        client.link.search('dart', 5, build: old),
        throwsA(isA<ClientUpdateRequired>()),
      );
    }
    expect((await client.link.recent(5, build: build)).states, hasLength(5));
  });
}
