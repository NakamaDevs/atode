@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:test/test.dart';

final _id1 = UuidValue.fromString('00000000-0000-4000-8000-000000000001');
final _id2 = UuidValue.fromString('00000000-0000-4000-8000-000000000002');

ClientInfo _client(
  UuidValue id,
  String label, {
  DateTime? used,
  DateTime? revoked,
}) => ClientInfo(
  id: id,
  label: label,
  createdAt: DateTime.utc(2026, 12, 1, 12),
  lastUsedAt: used,
  revokedAt: revoked,
);

LinkData _link(String title, {DateTime? readAt, DateTime? archivedAt}) =>
    LinkData(
      url: 'https://example.com/$title',
      normalizedUrl: 'https://example.com/$title',
      title: title,
      savedAt: DateTime.utc(2026, 12, 2, 12),
      tags: const [],
      favorite: false,
      readAt: readAt,
      archivedAt: archivedAt,
      source: 'chromeExtension',
    );

class FakeApi implements AccountApi {
  // The Sessions page has its own tests (GH-109).
  @override
  Future<List<LinkSession>> listSessions(int limit) async => const [];

  @override
  Future<int> renameSession(String tag, String name) async => 0;

  @override
  Future<int> removeSession(String tag) async => 0;

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) => _answer(
    'findLinks($limit, $cursor)',
    () => LinkStatePage(
      states: [
        for (final link in links)
          LinkStateData(
            link: link,
            readChangedAt: link.savedAt,
            archivedChangedAt: link.savedAt,
            tagsChangedAt: link.savedAt,
            favoriteChangedAt: link.savedAt,
          ),
      ],
    ),
  );

  Object? meError;
  Object? nextError;
  List<LinkData> links = [];
  List<ClientInfo> clients = [];
  final calls = <String>[];
  var tokens = 0;

  Future<T> _answer<T>(String call, T Function() body) async {
    calls.add(call);
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    return body();
  }

  @override
  Future<String> me() async {
    calls.add('me');
    if (meError != null) throw meError!;
    return 'ada';
  }

  @override
  Future<List<LinkData>> recentLinks(int limit) =>
      _answer('recentLinks($limit)', () => links);

  @override
  Future<List<ClientInfo>> listClients() =>
      _answer('listClients', () => clients);

  @override
  Future<NewClientToken> createClient(String label) =>
      _answer('createClient($label)', () {
        final client = _client(_id2, label);
        clients = [...clients, client];
        return NewClientToken(client: client, token: 'atode_new${tokens++}');
      });

  @override
  Future<NewClientToken> rotateToken(UuidValue clientId) => _answer(
    'rotateToken($clientId)',
    () => NewClientToken(
      client: clients.firstWhere((c) => c.id == clientId),
      token: 'atode_rotated${tokens++}',
    ),
  );

  /// The archived links that archivedPage pages through (GH-69), in
  /// their order. The cursor is the title of the last link of a page, so
  /// a delete between two pages moves no row, as on the server.
  List<LinkData> archived = [];

  @override
  Future<LinkPage> archivedPage(String? cursor, int limit) =>
      _answer('archivedPage($cursor, $limit)', () {
        int number(String title) => int.parse(title.substring(1));
        final after = [
          for (final l in archived)
            if (cursor == null || number(l.title) > number(cursor)) l,
        ];
        final page = after.take(limit).toList();
        return LinkPage(
          links: page,
          cursor: page.isEmpty ? (cursor ?? '') : page.last.title,
          hasMore: after.length > limit,
        );
      });

  @override
  Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls) =>
      _answer('deleteArchivedLinks(${normalizedUrls.length})', () {
        final keys = normalizedUrls.toSet();
        final gone = [
          for (final l in archived)
            if (keys.contains(l.normalizedUrl)) l.normalizedUrl,
        ];
        archived = [
          for (final l in archived)
            if (!keys.contains(l.normalizedUrl)) l,
        ];
        return gone;
      });

  List<BackupReportInfo> backups = [];

  /// What the next listBackupReports call throws (GH71-AC14).
  Object? backupsError;

  @override
  Future<List<BackupReportInfo>> listBackupReports() async {
    calls.add('listBackupReports');
    final error = backupsError;
    if (error != null) throw error;
    return backups;
  }

  @override
  Future<void> revokeClient(UuidValue clientId) =>
      _answer('revokeClient($clientId)', () {
        clients = [
          for (final c in clients)
            c.id == clientId
                ? c.copyWith(revokedAt: DateTime.utc(2026, 12, 8))
                : c,
        ];
      });
}

void main() {
  late FakeApi api;
  late AppController controller;
  late List<String> copied;
  var changes = 0;

  setUp(() {
    api = FakeApi();
    copied = [];
    changes = 0;
    controller = AppController(api, copyText: (text) async => copied.add(text))
      ..onChange = () => changes++;
  });

  group('M10-AC8: no session', () {
    test('shows the sign-in view', () async {
      api.meError = const SessionEnded();
      await controller.start();
      expect(controller.phase, Phase.signedOut);
      expect(controller.notice, isNull);
      expect(api.calls, ['me']);
    });

    test('says when the account is not invited, or sign-in failed', () async {
      api.meError = const SessionEnded();
      await controller.start(signin: 'not-invited');
      expect(controller.notice, contains('not invited'));
      await controller.start(signin: 'failed');
      expect(controller.notice, contains('failed'));
      await controller.start(signin: 'something-else');
      expect(controller.notice, isNull);
    });
  });

  group('M10-AC9: a session', () {
    test('shows the login, the links, and the clients', () async {
      api.links = [
        _link('unread'),
        _link('read', readAt: DateTime.utc(2026, 12, 3)),
        _link(
          'archived',
          readAt: DateTime.utc(2026, 12, 3),
          archivedAt: DateTime.utc(2026, 12, 4),
        ),
        _link(''),
      ];
      await controller.start(signin: 'failed');
      expect(controller.phase, Phase.signedIn);
      expect(controller.login, 'ada');
      expect(controller.notice, isNull);
      expect(api.calls, ['me', 'findLinks(100, null)']);
      await controller.showAddress('', '#settings');
      expect(api.calls, contains('listClients'));
      expect(
        [for (final l in controller.links) l.state],
        ['unread', 'read', 'archived', 'unread'],
      );
      final first = controller.links.first;
      expect(first.site, 'example.com');
      expect(first.url, 'https://example.com/unread');
      expect(first.saved, dateText(DateTime.utc(2026, 12, 2, 12)));
      expect(controller.links.last.title, 'https://example.com/');
    });
  });

  test('M10-AC10: each client shows its dates and state', () async {
    api.clients = [
      _client(_id1, 'Laptop', used: DateTime.utc(2026, 12, 5, 12)),
      _client(_id2, 'Phone', revoked: DateTime.utc(2026, 12, 6)),
    ];
    await controller.start(fragment: '#settings');
    final [laptop, phone] = controller.clients;
    expect(laptop.label, 'Laptop');
    expect(laptop.created, dateText(DateTime.utc(2026, 12, 1, 12)));
    expect(laptop.lastUsed, dateText(DateTime.utc(2026, 12, 5, 12)));
    expect(laptop.revoked, isFalse);
    expect(phone.lastUsed, 'never');
    expect(phone.revoked, isTrue);
  });

  group('M10-AC11: add a client', () {
    test('shows the token once, copies it, and forgets it', () async {
      await controller.start(fragment: '#settings');
      await controller.addClient('  Work laptop ');
      expect(api.calls, contains('createClient(Work laptop)'));
      expect(controller.shownToken, 'atode_new0');
      expect(controller.shownTokenLabel, 'Work laptop');
      expect([for (final c in controller.clients) c.label], ['Work laptop']);
      await controller.copyToken();
      expect(copied, ['atode_new0']);
      expect(controller.copied, isTrue);
      controller.closeToken();
      expect(controller.shownToken, isNull);
      expect(controller.copied, isFalse);
    });

    test('an empty label is refused before the call', () async {
      await controller.start(fragment: '#settings');
      await controller.addClient('   ');
      expect(api.calls.where((c) => c.startsWith('createClient')), isEmpty);
      expect(controller.notice, contains('name'));
    });

    test('a refusal from the server shows its message', () async {
      await controller.start(fragment: '#settings');
      api.nextError = const ApiRefused('A label needs 1 to 60 characters.');
      await controller.addClient('x' * 100);
      expect(controller.notice, 'A label needs 1 to 60 characters.');
      expect(controller.shownToken, isNull);
      expect(controller.busy, isFalse);
    });

    test('a failed copy says so', () async {
      controller = AppController(
        api,
        copyText: (_) async => throw StateError('no'),
      );
      await controller.start(fragment: '#settings');
      await controller.addClient('Laptop');
      await controller.copyToken();
      expect(controller.copied, isFalse);
      expect(controller.notice, contains('Select the token'));
    });
  });

  group('M10-AC12: rotate and revoke ask first', () {
    setUp(() => api.clients = [_client(_id1, 'Laptop')]);

    test('rotate shows the new token once', () async {
      await controller.start(fragment: '#settings');
      controller.ask(_id1, ClientAction.rotate);
      expect(controller.confirming, (id: _id1, action: ClientAction.rotate));
      expect(api.calls.where((c) => c.startsWith('rotate')), isEmpty);
      await controller.confirm();
      expect(api.calls, contains('rotateToken($_id1)'));
      expect(controller.shownToken, 'atode_rotated0');
      expect(controller.confirming, isNull);
    });

    test('revoke shows the client as revoked', () async {
      await controller.start(fragment: '#settings');
      controller.ask(_id1, ClientAction.revoke);
      await controller.confirm();
      expect(api.calls, contains('revokeClient($_id1)'));
      expect(controller.clients.single.revoked, isTrue);
      expect(controller.shownToken, isNull);
    });

    test('cancel calls nothing', () async {
      await controller.start(fragment: '#settings');
      controller.ask(_id1, ClientAction.revoke);
      controller.cancel();
      await controller.confirm();
      expect(api.calls.where((c) => c.startsWith('revoke')), isEmpty);
      expect(controller.clients.single.revoked, isFalse);
    });
  });

  group('GH71-AC14: the backups', () {
    BackupReportInfo report(
      String label, {
      bool ok = true,
      String? error,
      int linkCount = 25,
    }) => BackupReportInfo(
      clientId: _id1,
      clientLabel: label,
      device: 'desktop-macos',
      at: DateTime.utc(2026, 12, 14, 21, 5),
      ok: ok,
      linkCount: linkCount,
      error: error,
      appVersion: '0.5.0',
      name: ok ? 'atode-backup-20261214T210500Z-desktop-macos' : null,
      receivedAt: DateTime.utc(2026, 12, 14, 21, 6),
    );

    test(
      'each report shows the device, the time, the result, and the count',
      () async {
        api.backups = [
          report('Desktop on macOS'),
          report(
            'iPhone',
            ok: false,
            error: 'iCloud Drive is off on this Mac.',
            linkCount: 0,
          ),
          report('Old Mac', linkCount: 1),
        ];
        await controller.start(fragment: '#settings');
        expect(api.calls, contains('listBackupReports'));
        final [desktop, phone, old] = controller.backups!;
        expect(desktop.label, 'Desktop on macOS');
        expect(desktop.at, timeText(DateTime.utc(2026, 12, 14, 21, 5)));
        expect(desktop.ok, isTrue);
        expect(desktop.result, 'Good, 25 links');
        expect(phone.ok, isFalse);
        expect(phone.result, 'Failed: iCloud Drive is off on this Mac.');
        expect(old.result, 'Good, 1 link');
      },
    );

    test('no report gives an empty list', () async {
      await controller.start(fragment: '#settings');
      expect(controller.backups, isEmpty);
    });

    test('a failed read keeps the page and says so', () async {
      api.links = [_link('unread')];
      api.backupsError = Exception('no such method');
      await controller.start();
      await controller.showAddress('', '#settings');
      expect(controller.phase, Phase.signedIn);
      expect(controller.links, hasLength(1));
      expect(controller.backups, isNull);
      expect(controller.notice, isNull);
    });

    test('a 401 while it loads shows the sign-in view', () async {
      api.backupsError = const SessionEnded();
      await controller.start(fragment: '#settings');
      expect(controller.phase, Phase.signedOut);
    });

    test('the time has the hour and the minute', () {
      final time = DateTime.utc(2026, 12, 14, 21, 5);
      final local = time.toLocal();
      expect(
        timeText(time),
        '${dateText(time)} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}',
      );
    });
  });

  group('M10-AC13: failures', () {
    test('a 401 during a call shows the sign-in view', () async {
      api.clients = [_client(_id1, 'Laptop')];
      await controller.start(fragment: '#settings');
      await controller.addClient('Phone');
      api.nextError = const SessionEnded();
      controller.ask(_id1, ClientAction.rotate);
      await controller.confirm();
      expect(controller.phase, Phase.signedOut);
      expect(controller.clients, isEmpty);
      expect(controller.shownToken, isNull);
    });

    test('a 401 while the lists load shows the sign-in view', () async {
      api.nextError = const SessionEnded();
      await controller.start();
      expect(controller.phase, Phase.signedOut);
    });

    test('another failure shows a message and keeps the page', () async {
      api.clients = [_client(_id1, 'Laptop')];
      await controller.start(fragment: '#settings');
      api.nextError = Exception('network');
      await controller.addClient('Phone');
      expect(controller.phase, Phase.signedIn);
      expect(controller.notice, contains('did not answer'));
      expect(controller.clients.single.label, 'Laptop');
      expect(controller.busy, isFalse);
      expect(changes, greaterThan(0));
    });
  });

  group('GH69-AC6 and AC7: the archive view', () {
    final archivedAt = DateTime.utc(2026, 12, 9);
    List<LinkData> archived(int count) => [
      for (var i = 0; i < count; i++) _link('a$i', archivedAt: archivedAt),
    ];

    Future<void> openArchive(int count) async {
      api.archived = archived(count);
      await controller.start();
      api.calls.clear();
      await controller.openArchive();
    }

    test('GH69-AC18: reads only the first page, and more on request', () async {
      await openArchive(1001);
      expect(api.calls, ['me', 'archivedPage(null, 500)']);
      expect(controller.archived, hasLength(500));
      expect(controller.archived!.first.title, 'a0');
      expect(controller.moreArchived, isTrue);
      await controller.showMoreArchived();
      await controller.showMoreArchived();
      expect(api.calls, [
        'me',
        'archivedPage(null, 500)',
        'archivedPage(a499, 500)',
        'archivedPage(a999, 500)',
      ]);
      expect(controller.archived, hasLength(1001));
      expect(controller.moreArchived, isFalse);
      final calls = api.calls.length;
      await controller.showMoreArchived();
      expect(api.calls, hasLength(calls));
    });

    test('GH69-AC18: a delete of the whole page reads the next one', () async {
      await openArchive(600);
      controller
        ..selectAll()
        ..askDeleteSelected();
      expect(controller.deleteQuestion, 'Delete 500 archived links?');
      await controller.confirmDelete();
      // The next page starts after the last deleted link: no row skipped.
      expect(api.calls.last, 'archivedPage(a499, 500)');
      expect(controller.archived, hasLength(100));
      expect(controller.archived!.first.title, 'a500');
      expect(controller.moreArchived, isFalse);
    });

    test('deletes one link after the confirmation', () async {
      await openArchive(3);
      controller.askDeleteOne('https://example.com/a1');
      expect(controller.deleteQuestion, 'Delete 1 archived link?');
      expect(api.calls, ['me', 'archivedPage(null, 500)']);
      await controller.confirmDelete();
      expect(api.calls, contains('deleteArchivedLinks(1)'));
      expect([for (final r in controller.archived!) r.title], ['a0', 'a2']);
      expect(controller.deleteQuestion, isNull);
    });

    test('cancel deletes nothing', () async {
      await openArchive(3);
      controller.askDeleteOne('https://example.com/a1');
      controller.cancelDelete();
      expect(controller.deleteQuestion, isNull);
      expect(api.calls, ['me', 'archivedPage(null, 500)']);
      expect(controller.archived, hasLength(3));
    });

    test('deletes the selected links', () async {
      await openArchive(4);
      controller
        ..toggleSelected('https://example.com/a0')
        ..toggleSelected('https://example.com/a2');
      expect(controller.selected, hasLength(2));
      controller.askDeleteSelected();
      expect(controller.deleteQuestion, 'Delete 2 archived links?');
      await controller.confirmDelete();
      expect([for (final r in controller.archived!) r.title], ['a1', 'a3']);
      expect(controller.selected, isEmpty);
    });

    test('select all deletes the 500 shown links in 5 calls', () async {
      await openArchive(500);
      controller.selectAll();
      controller.askDeleteSelected();
      expect(controller.deleteQuestion, 'Delete 500 archived links?');
      await controller.confirmDelete();
      expect(
        api.calls.where((c) => c.startsWith('deleteArchivedLinks')),
        List.filled(5, 'deleteArchivedLinks(100)'),
      );
      expect(controller.archived, isEmpty);
      expect(api.archived, isEmpty);
    });

    test('no selection asks nothing', () async {
      await openArchive(2);
      controller.askDeleteSelected();
      expect(controller.deleteQuestion, isNull);
    });

    test('a failure keeps the links that the server did not delete', () async {
      api.archived = archived(200);
      controller = AppController(_FailSecond(api));
      await controller.start();
      await controller.openArchive();
      controller
        ..selectAll()
        ..askDeleteSelected();
      await controller.confirmDelete();
      expect(controller.archived, hasLength(100));
      expect(controller.notice, isNotNull);
      expect(controller.busy, isFalse);
    });
  });
}

/// An [AccountApi] whose second delete call fails.
class _FailSecond implements AccountApi {
  // The Sessions page has its own tests (GH-109).
  @override
  Future<List<LinkSession>> listSessions(int limit) async => const [];

  @override
  Future<int> renameSession(String tag, String name) async => 0;

  @override
  Future<int> removeSession(String tag) async => 0;

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async => LinkStatePage(states: const []);

  _FailSecond(this.inner);

  final FakeApi inner;
  var deletes = 0;

  @override
  Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls) {
    if (++deletes == 2) return Future.error(Exception('offline'));
    return inner.deleteArchivedLinks(normalizedUrls);
  }

  @override
  Future<LinkPage> archivedPage(String? cursor, int limit) =>
      inner.archivedPage(cursor, limit);

  @override
  Future<String> me() => inner.me();

  @override
  Future<List<LinkData>> recentLinks(int limit) => inner.recentLinks(limit);

  @override
  Future<List<ClientInfo>> listClients() => inner.listClients();

  @override
  Future<NewClientToken> createClient(String label) =>
      inner.createClient(label);

  @override
  Future<List<BackupReportInfo>> listBackupReports() =>
      inner.listBackupReports();

  @override
  Future<NewClientToken> rotateToken(UuidValue clientId) =>
      inner.rotateToken(clientId);

  @override
  Future<void> revokeClient(UuidValue clientId) => inner.revokeClient(clientId);
}
