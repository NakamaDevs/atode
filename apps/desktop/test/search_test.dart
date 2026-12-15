/// GH-97: search and filter all links in the desktop app (GH97-AC15 to
/// AC19 and AC21).
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/desktop_controller.dart';
import 'package:atode_desktop/src/search.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final start = DateTime.utc(2026, 12, 1);

/// A link on the fake server, saved [minutes] after [start].
LinkState serverLink(
  String path, {
  required String title,
  int minutes = 0,
  List<String> tags = const [],
}) {
  final link = Link.capture(
    url: 'https://example.com/$path',
    title: title,
    savedAt: start.add(Duration(minutes: minutes)),
    source: LinkSource.chromeExtension,
  ).copyWith(tags: tags);
  return LinkState.created(link);
}

void main() {
  Future<TestApp> signedIn() async {
    final app = TestApp();
    await app.signInBefore();
    await app.controller.load();
    return app;
  }

  test('GH97-AC15: a search and filters ask link.find, and the list shows '
      'the answer', () async {
    final app = await signedIn();
    app.server.put(serverLink('rail', title: 'Rail maps', tags: ['travel']));
    app.server.put(serverLink('sea', title: 'Sea maps', minutes: 1));
    final controller = app.controller;

    await controller.setQuery('rail');
    expect(app.server.findCalls.last.query.text, 'rail');
    expect(app.server.findCalls.last.query.archived, isFalse);
    expect(app.server.findCalls.last.query.read, isFalse);
    expect([for (final link in controller.links) link.title], ['Rail maps']);

    await controller.setSearch(
      controller.search.copyWith(text: 'maps', tags: ['travel']),
    );
    expect(app.server.findCalls.last.query.tags, ['travel']);
    expect([for (final link in controller.links) link.title], ['Rail maps']);
    expect(controller.searchNote, isNull);
  });

  test('GH97-AC15: no search and no filter reads the local copy', () async {
    final app = await signedIn();
    final calls = app.server.findCalls.length;
    await app.controller.setFilter(LinkFilter.read);
    await app.controller.setQuery('   ');
    expect(app.server.findCalls.length, calls);
  });

  test('GH97-AC16: "Show more" reads the next page', () async {
    final app = await signedIn();
    for (var i = 0; i < 60; i++) {
      app.server.put(serverLink('p$i', title: 'Paged $i', minutes: i));
    }
    final controller = app.controller;
    await controller.setQuery('paged');
    expect(controller.links, hasLength(DesktopController.findPageSize));
    expect(controller.hasMore, isTrue);

    await controller.showMore();
    expect(app.server.findCalls.last.cursor, isNotNull);
    expect(controller.links, hasLength(60));
    expect(controller.links.first.title, 'Paged 59');
    expect(controller.links.last.title, 'Paged 0');
    expect(controller.hasMore, isFalse);
  });

  test(
    'GH97-AC17: without a sign-in the list comes from the local copy',
    () async {
      final app = TestApp();
      await app.controller.load();
      await app.service.save('https://example.com/rail', title: 'Rail maps');
      final controller = app.controller;
      await controller.setSearch(
        controller.search.copyWith(text: 'rail', hasHighlights: () => true),
      );
      expect(app.server.findCalls, isEmpty);
      expect([for (final link in controller.links) link.title], ['Rail maps']);
      expect(controller.searchNote, contains('Sign in'));
    },
  );

  test('GH97-AC17: when the server does not answer the list comes from the '
      'local copy', () async {
    final app = await signedIn();
    await app.service.save('https://example.com/rail', title: 'Rail maps');
    app.server.offline = true;
    await app.controller.setQuery('rail');
    expect(app.server.findCalls, isNotEmpty);
    expect(
      [for (final link in app.controller.links) link.title],
      ['Rail maps'],
    );
    expect(app.controller.searchNote, contains('did not answer'));
  });

  test('GH97-AC18: the app keeps the last query', () async {
    final first = await signedIn();
    await first.controller.setSearch(
      const DesktopSearch(
        text: 'rail',
        tab: LinkFilter.read,
        tags: ['travel'],
        hasArticle: true,
        source: 'goodLinks',
        attributePath: 'goodlinks.fields.author',
        attributeValue: 'Ada',
      ).copyWith(savedFrom: DateTime.utc(2026, 12, 2)),
    );

    final second = TestApp();
    second.area.values.addAll(first.area.values);
    await second.signInBefore();
    await second.controller.load();
    final search = second.controller.search;
    expect(search.text, 'rail');
    expect(search.tab, LinkFilter.read);
    expect(search.tags, ['travel']);
    expect(search.hasArticle, isTrue);
    expect(search.source, 'goodLinks');
    expect(search.savedFrom, DateTime.utc(2026, 12, 2));
    expect(search.attributePath, 'goodlinks.fields.author');
    expect(search.attributeValue, 'Ada');
    expect(second.server.findCalls.last.query.text, 'rail');
  });

  test('GH97-AC19: the attribute filter makes a nested JSON object', () {
    expect(
      attributesJson('goodlinks.fields.wordCount', '1200'),
      '{"goodlinks":{"fields":{"wordCount":1200}}}',
    );
    expect(
      attributesJson('goodlinks.fields.author', 'Ada'),
      '{"goodlinks":{"fields":{"author":"Ada"}}}',
    );
    expect(attributesJson('a.b', 'true'), '{"a":{"b":true}}');
    expect(attributesJson('a', '"1200"'), '{"a":"1200"}');
    expect(attributesJson('', 'x'), isNull);
    expect(() => attributesJson('a..b', 'x'), throwsFormatException);
  });

  test(
    'GH97-AC21: a change that waits for sync shows in the results',
    () async {
      final app = await signedIn();
      app.server.put(serverLink('rail', title: 'Rail maps'));
      final controller = app.controller;
      await controller.syncNow();
      await controller.setQuery('rail');
      expect([for (final link in controller.links) link.title], ['Rail maps']);

      await controller.setRead(controller.links.single, true);
      expect(controller.links, isEmpty);
    },
  );
}
