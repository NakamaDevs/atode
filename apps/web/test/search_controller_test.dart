@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/search.dart';
import 'package:test/test.dart';

LinkData _link(String title) => LinkData(
  url: 'https://example.com/$title',
  normalizedUrl: 'https://example.com/$title',
  title: title,
  savedAt: DateTime.utc(2026, 12, 2, 12),
  tags: const [],
  favorite: false,
  source: 'chromeExtension',
);

LinkStateData _state(String title) {
  final link = _link(title);
  return LinkStateData(
    link: link,
    readChangedAt: link.savedAt,
    archivedChangedAt: link.savedAt,
    tagsChangedAt: link.savedAt,
    favoriteChangedAt: link.savedAt,
  );
}

/// An [AccountApi] for the search: [found] holds the answer pages of
/// findLinks in order; each page has a cursor when another page follows.
class SearchApi implements AccountApi {
  final calls = <String>[];
  final queries = <LinkQuery>[];
  List<LinkData> recent = [_link('recent')];
  List<List<String>> found = [];
  Object? findError;

  @override
  Future<String> me() async => 'ada';

  @override
  Future<List<LinkData>> recentLinks(int limit) async {
    calls.add('recentLinks($limit)');
    return recent;
  }

  @override
  Future<List<ClientInfo>> listClients() async => const [];

  @override
  Future<List<BackupReportInfo>> listBackupReports() async => const [];

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async {
    calls.add('findLinks($limit, $cursor)');
    // The main list (GH-108).
    if (limit != searchPageSize) {
      return LinkStatePage(states: [for (final l in recent) _state(l.title)]);
    }
    queries.add(query);
    final error = findError;
    if (error != null) {
      findError = null;
      throw error;
    }
    final index = cursor == null ? 0 : int.parse(cursor);
    return LinkStatePage(
      states: [for (final title in found[index]) _state(title)],
      cursor: index + 1 < found.length ? '${index + 1}' : null,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late SearchApi api;
  late AppController controller;
  late List<String> addresses;

  setUp(() {
    api = SearchApi();
    addresses = [];
    controller = AppController(api, go: addresses.add);
  });

  List<String> titles(List<LinkRow>? rows) => [
    for (final row in rows ?? const <LinkRow>[]) row.title,
  ];

  test('GH99-AC5: a search shows the links of the answer', () async {
    await controller.start();
    api.found = [
      ['zephyr-1', 'zephyr-2'],
    ];
    await controller.find(
      const WebSearch(text: 'zephyr', state: SearchState.unread),
    );
    expect(api.calls.last, 'findLinks($searchPageSize, null)');
    final query = api.queries.single;
    expect(query.text, 'zephyr');
    expect(query.archived, isFalse);
    expect(query.read, isFalse);
    expect(titles(controller.results), ['zephyr-1', 'zephyr-2']);
    expect(controller.search.text, 'zephyr');
  });

  test('GH99-AC7: Show more reads the next page', () async {
    await controller.start();
    api.found = [
      ['a', 'b'],
      ['c'],
    ];
    await controller.find(const WebSearch(text: 'x'));
    expect(controller.moreResults, isTrue);
    await controller.showMoreResults();
    expect(api.calls.last, 'findLinks($searchPageSize, 1)');
    expect(titles(controller.results), ['a', 'b', 'c']);
    expect(controller.moreResults, isFalse);
    expect(api.queries.last.text, 'x');
  });

  test('GH99-AC8: no search and no filter is the list of before', () async {
    await controller.start();
    api.found = [
      ['found'],
    ];
    await controller.find(const WebSearch(text: 'x'));
    await controller.clearSearch();
    expect(controller.results, isNull);
    expect(controller.search.isEmpty, isTrue);
    expect(titles(controller.links), ['recent']);
    expect(api.calls.last, 'findLinks(100, null)');
    expect(addresses.last, '/');

    final before = api.calls.length;
    await controller.find(const WebSearch(text: '  '));
    expect(controller.results, isNull);
    expect(
      api.calls.skip(before),
      isNot(contains(startsWith('findLinks($searchPageSize'))),
    );
  });

  test('GH99-AC9: a search updates the address', () async {
    await controller.start();
    api.found = [<String>[]];
    await controller.find(
      WebSearch(
        text: 'night trains',
        state: SearchState.read,
        tags: const ['travel', 'rail'],
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 3),
      ),
    );
    expect(addresses, [
      '/?q=night+trains&state=read&tag=travel&tag=rail'
          '&from=2026-12-01&to=2026-12-03',
    ]);
  });

  test('GH99-AC10: a shared address runs its search at start', () async {
    api.found = [
      ['shared'],
    ];
    await controller.start(
      search: '?q=zephyr&state=archived&attr=goodlinks.fields.author&value=Ada',
    );
    expect(controller.phase, Phase.signedIn);
    expect(controller.search.text, 'zephyr');
    expect(controller.search.state, SearchState.archived);
    final query = api.queries.single;
    expect(query.text, 'zephyr');
    expect(query.archived, isTrue);
    expect(query.attributes, '{"goodlinks":{"fields":{"author":"Ada"}}}');
    expect(titles(controller.results), ['shared']);
    expect(controller.notice, isNull);
  });

  test('GH99-AC11: the notice names a parameter that is not valid', () async {
    api.found = [<String>[]];
    await controller.start(search: '?q=x&state=old&from=2026-13-40');
    expect(controller.notice, contains('state'));
    expect(controller.notice, contains('from'));
    expect(api.queries.single.text, 'x');
  });

  test('GH99-AC12: a refusal keeps the results', () async {
    await controller.start();
    api.found = [
      ['kept'],
    ];
    await controller.find(const WebSearch(text: 'x'));
    api.findError = const ApiRefused('The source "fax" is not known.');
    await controller.find(const WebSearch(text: 'y'));
    expect(controller.notice, 'The source "fax" is not known.');
    expect(titles(controller.results), ['kept']);
    expect(controller.phase, Phase.signedIn);
  });

  test('GH99-AC13: an attribute path with an empty key is not sent', () async {
    await controller.start();
    final before = api.calls.length;
    await controller.find(
      const WebSearch(attributePath: 'goodlinks..author', attributeValue: 'x'),
    );
    expect(api.calls.length, before);
    expect(controller.notice, contains('empty key'));
  });

  test(
    'GH99-AC13: a shared address with an empty key runs no search',
    () async {
      await controller.start(search: '?attr=a..b&value=x');
      expect(controller.phase, Phase.signedIn);
      expect(api.queries, isEmpty);
      expect(controller.notice, contains('empty key'));
    },
  );

  test('a 401 during a search signs the person out (M10-AC13)', () async {
    await controller.start();
    api.findError = const SessionEnded();
    await controller.find(const WebSearch(text: 'x'));
    expect(controller.phase, Phase.signedOut);
  });
}
