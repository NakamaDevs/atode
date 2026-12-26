@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:test/test.dart';

LinkStateData _state(String title) {
  final at = DateTime.utc(2026, 12, 2, 12);
  return LinkStateData(
    link: LinkData(
      url: 'https://example.com/$title',
      normalizedUrl: 'https://example.com/$title',
      title: title,
      savedAt: at,
      tags: const [],
      favorite: false,
      source: 'chromeExtension',
    ),
    readChangedAt: at,
    archivedChangedAt: at,
    tagsChangedAt: at,
    favoriteChangedAt: at,
  );
}

/// An [AccountApi] with the sessions [counts]: the links of each tag.
class SessionsApi implements AccountApi {
  final calls = <String>[];
  Map<String, int> counts = {'session:New': 2, 'session:Old': 60};
  Object? error;

  @override
  Future<String> me() async => 'ada';

  @override
  Future<List<LinkData>> recentLinks(int limit) async => const [];

  @override
  Future<List<ClientInfo>> listClients() async => const [];

  @override
  Future<List<BackupReportInfo>> listBackupReports() async => const [];

  @override
  Future<List<LinkSession>> listSessions(int limit) async {
    calls.add('list $limit');
    if (error != null) throw error!;
    return [
      for (final entry in counts.entries)
        LinkSession(
          tag: entry.key,
          links: entry.value,
          savedAt: DateTime.utc(2026, 12, 2, 12),
        ),
    ];
  }

  @override
  Future<int> renameSession(String tag, String name) async {
    calls.add('rename $tag $name');
    if (error != null) throw error!;
    counts = {
      for (final entry in counts.entries)
        entry.key == tag ? 'session:$name' : entry.key: entry.value,
    };
    return counts['session:$name']!;
  }

  @override
  Future<int> removeSession(String tag) async {
    calls.add('remove $tag');
    final count = counts[tag]!;
    counts = {...counts}..remove(tag);
    return count;
  }

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async {
    // The main list reads its first page with no filter.
    if (query.tags == null) return LinkStatePage(states: []);
    calls.add('find ${query.tags} $cursor');
    final all = counts[query.tags!.single] ?? 0;
    final from = cursor == null ? 0 : int.parse(cursor);
    final to = from + limit < all ? from + limit : all;
    return LinkStatePage(
      states: [for (var i = from; i < to; i++) _state('$i')],
      cursor: to < all ? '$to' : null,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late SessionsApi api;
  late AppController controller;
  late List<String> addresses;

  setUp(() {
    api = SessionsApi();
    addresses = [];
    controller = AppController(api, go: addresses.add);
  });

  test('GH109-AC22: #sessions opens the list of the sessions', () async {
    await controller.start(fragment: '#sessions');
    final sessions = controller.sessions;
    expect(sessions.open, isTrue);
    expect(sessions.current, isNull);
    expect(
      [for (final row in sessions.rows) (row.name, row.countText)],
      [('New', '2 tabs'), ('Old', '60 tabs')],
    );
    expect(api.calls, ['list 500']);

    sessions.close();
    expect(sessions.open, isFalse);
    expect(addresses.last, '/');
  });

  test('GH109-AC22: the page without the fragment does not read the '
      'sessions', () async {
    await controller.start();
    expect(controller.sessions.open, isFalse);
    expect(api.calls, isEmpty);
    await controller.sessions.openList();
    expect(controller.sessions.rows, hasLength(2));
    expect(addresses.last, '/#sessions');
  });

  test('GH109-AC22: ?tag=…#sessions opens that session, in pages', () async {
    await controller.start(search: '?tag=session%3AOld', fragment: '#sessions');
    final sessions = controller.sessions;
    expect(sessions.current?.name, 'Old');
    expect(sessions.links, hasLength(50));
    expect(sessions.more, isTrue);
    // The normal list does not also run the search.
    expect(api.calls, ['list 500', 'find [session:Old] null']);
    await sessions.showMore();
    expect(sessions.links, hasLength(60));
    expect(sessions.more, isFalse);
    expect(api.calls.last, 'find [session:Old] 50');

    await sessions.openSession('session:New');
    expect(addresses.last, '/?tag=session%3ANew#sessions');
    expect(sessions.links, hasLength(2));
  });

  test('a session that is gone shows the list and the reason', () async {
    await controller.start(search: '?tag=session%3AX', fragment: '#sessions');
    expect(controller.sessions.current, isNull);
    expect(controller.sessions.rows, hasLength(2));
    expect(controller.notice, 'The session "X" has no links.');
    expect(addresses.last, '/#sessions');
  });

  test('GH109-AC22: a new fragment in an open page opens and closes the '
      'sessions', () async {
    await controller.start();
    await controller.showAddress('', '#sessions');
    expect(controller.sessions.open, isTrue);
    await controller.showAddress('', '');
    expect(controller.sessions.open, isFalse);
  });

  test('GH109-AC23: a rename changes the open session and the '
      'address', () async {
    await controller.start(search: '?tag=session%3ANew', fragment: '#sessions');
    final sessions = controller.sessions..startRename('session:New');
    await sessions.rename('  ');
    expect(controller.notice, 'Enter a name for the session.');
    await sessions.rename(' Taxes ');
    expect(api.calls, contains('rename session:New Taxes'));
    expect(sessions.renaming, isNull);
    expect(sessions.current?.name, 'Taxes');
    expect(addresses.last, '/?tag=session%3ATaxes#sessions');

    sessions.startRename('session:Taxes');
    api.error = const ApiRefused('A session with this name exists.');
    await sessions.rename('Old');
    expect(controller.notice, 'A session with this name exists.');
    expect(sessions.renaming, 'session:Taxes');
    expect(sessions.current?.name, 'Taxes');
  });

  test('GH109-AC24: the tag goes only after a confirmation', () async {
    await controller.start(fragment: '#sessions');
    final sessions = controller.sessions..askRemove('session:New');
    expect(sessions.removing, 'session:New');
    sessions.cancel();
    await sessions.confirmRemove();
    expect(api.calls, ['list 500']);

    sessions.askRemove('session:New');
    await sessions.confirmRemove();
    expect(api.calls, contains('remove session:New'));
    expect([for (final row in sessions.rows) row.name], ['Old']);
    expect(
      controller.notice,
      'Removed the session "New". Its 2 links stay in Atode.',
    );
  });

  test('GH109-AC22: a visible page reads the list again, but not during an '
      'edit', () async {
    await controller.start(fragment: '#sessions');
    api.counts = {'session:Third': 1};
    await controller.sessions.refresh();
    expect(controller.sessions.rows.single.countText, '1 tab');
    api.calls.clear();
    controller.sessions.startRename('session:Third');
    await controller.sessions.refresh();
    expect(api.calls, isEmpty);
  });

  test('a session that ended shows the sign-in page', () async {
    await controller.start(fragment: '#sessions');
    api.error = const SessionEnded();
    await controller.sessions.openList();
    expect(controller.phase, Phase.signedOut);
    expect(controller.sessions.open, isFalse);
    expect(controller.sessions.rows, isEmpty);
  });
}
