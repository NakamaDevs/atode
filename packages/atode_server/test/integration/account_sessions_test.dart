/// GH-109: the sessions of the web app: `account.listSessions`,
/// `renameSession`, and `removeSession` (GH109-AC19 to AC21).
@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

final day = DateTime.utc(2026, 12, 1);

void main() {
  late Serverpod pod;
  late String origin;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    origin = publicOrigin(pod).toString();
  });

  tearDownAll(() async {
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() => resetAccounts(pod));

  /// The account of GitHub user [id]: a client with a token, and the web
  /// app with the session cookie.
  Future<({Client token, Client web})> account(int id) async {
    final session = await pod.createSession();
    final String token, cookie;
    try {
      final accounts = Accounts(session);
      final row = await accounts.findOrCreate(
        githubUserId: id,
        githubLogin: 'user$id',
      );
      token = (await accounts.createClient(row.id!, 'GH-109')).token;
      cookie = await WebSessions(session).create(row.id!);
    } finally {
      await session.close();
    }
    final client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..session = cookie
      ..origin = origin;
    final web = proxy.client();
    addTearDown(() async {
      client.close();
      web.close();
      await proxy.close();
    });
    return (token: client, web: web);
  }

  LinkData link(String path, List<String> tags, {int minutes = 0}) => LinkData(
    url: 'https://example.com/$path',
    normalizedUrl: 'https://example.com/$path',
    title: path,
    savedAt: day.add(Duration(minutes: minutes)),
    tags: tags,
    favorite: false,
    source: 'chromeExtension',
  );

  Future<Map<String, List<String>>> tags(Client token) async => {
    for (final state in (await token.link.find(LinkQuery(), 100)).states)
      state.link.title: state.link.tags,
  };

  Matcher refused(String message) => throwsA(
    isA<InvalidUpdateRequest>().having((e) => e.message, 'message', message),
  );

  test('GH109-AC19: the sessions of the account, newest first, with the '
      'number of links', () async {
    final ada = await account(10901);
    final bob = await account(10902);
    await ada.token.link.save([
      link('a', ['session:Old', 'travel']),
      link('b', ['session:Old', 'session:New "1"'], minutes: 5),
      link('c', ['session:New "1"'], minutes: 9),
      link('d', ['sessions', 'a session:x', 'session:'], minutes: 20),
    ]);
    await bob.token.link.save([
      link('e', ['session:Bob']),
    ]);
    // An archived link stays in its session. A deleted one does not.
    final found = (await ada.token.link.find(LinkQuery(), 100)).states;
    LinkStateData state(String title) =>
        found.singleWhere((s) => s.link.title == title);
    final later = DateTime.now().toUtc();
    await ada.token.link.update([
      state('a').copyWith(
        link: state('a').link.copyWith(archivedAt: later),
        archivedChangedAt: later,
      ),
      state('c').copyWith(deletedAt: later),
    ]);

    final sessions = await ada.web.account.listSessions(100);
    expect(
      [for (final s in sessions) (s.tag, s.links, s.savedAt.toUtc())],
      [
        ('session:New "1"', 1, day.add(const Duration(minutes: 5))),
        ('session:Old', 2, day.add(const Duration(minutes: 5))),
      ],
    );
    expect(await ada.web.account.listSessions(1), hasLength(1));
    for (final limit in [0, 501]) {
      await expectLater(
        ada.web.account.listSessions(limit),
        throwsA(isA<InvalidListRequest>()),
      );
    }
  });

  test('GH109-AC20: a rename changes the tag in each link of the session, '
      'keeps the other tags, and goes to the other clients', () async {
    final ada = await account(10903);
    final bob = await account(10904);
    await ada.token.link.save([
      link('a', ['first', 'session:Old', 'last']),
      link('b', ['session:Old'], minutes: 1),
      link('c', ['session:Other'], minutes: 2),
    ]);
    await bob.token.link.save([
      link('a', ['session:Old']),
    ]);
    final before = await ada.token.link.changes(null, 100);

    expect(
      await ada.web.account.renameSession('session:Old', ' Taxes 2026 '),
      2,
    );
    expect(await tags(ada.token), {
      'a': ['first', 'session:Taxes 2026', 'last'],
      'b': ['session:Taxes 2026'],
      'c': ['session:Other'],
    });
    expect(await tags(bob.token), {
      'a': ['session:Old'],
    });
    final after = await ada.token.link.changes(before.cursor, 100);
    expect({for (final s in after.states) s.link.title}, {'a', 'b'});
    for (final state in after.states) {
      expect(state.tagsChangedAt.isAfter(state.link.savedAt), isTrue);
      expect(state.readChangedAt, state.link.savedAt);
    }
    // An older state of another client does not bring the old tag back.
    await ada.token.link.update([before.states.first]);
    expect(
      (await tags(ada.token)).values.expand((t) => t),
      isNot(contains('session:Old')),
    );

    for (final (tag, name, message) in [
      ('session:Taxes 2026', 'Other', 'A session with this name exists.'),
      ('session:Gone', 'X', 'The session was not found.'),
      ('first', 'X', 'The session was not found.'),
      ('session:Other', '  ', 'A name needs 1 to 100 characters.'),
      ('session:Other', 'x' * 101, 'A name needs 1 to 100 characters.'),
    ]) {
      await expectLater(
        ada.web.account.renameSession(tag, name),
        refused(message),
      );
    }
  });

  test('GH109-AC21: a removed session keeps its links', () async {
    final ada = await account(10905);
    await ada.token.link.save([
      link('a', ['session:Old', 'keep']),
      link('b', ['session:Old'], minutes: 1),
    ]);
    expect(await ada.web.account.removeSession('session:Old'), 2);
    expect(await tags(ada.token), {
      'a': ['keep'],
      'b': isEmpty,
    });
    expect(await ada.web.account.listSessions(100), isEmpty);
    await expectLater(
      ada.web.account.removeSession('session:Old'),
      refused('The session was not found.'),
    );
    // Another tag is not a session, so this call never removes it.
    await expectLater(
      ada.web.account.removeSession('keep'),
      refused('The session was not found.'),
    );
  });

  test('GH109-AC19: a call without the cookie is refused', () async {
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..origin = origin;
    final web = proxy.client();
    addTearDown(() async {
      web.close();
      await proxy.close();
    });
    final refusal = throwsA(
      isA<ServerpodClientHttpException>().having(
        (e) => e.statusCode,
        'statusCode',
        401,
      ),
    );
    await expectLater(web.account.listSessions(10), refusal);
    await expectLater(web.account.renameSession('session:A', 'B'), refusal);
    await expectLater(web.account.removeSession('session:A'), refusal);
  });
}
