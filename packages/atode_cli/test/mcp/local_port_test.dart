import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_mcp/atode_mcp.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import '../cli/harness.dart';

void main() {
  late Harness h;
  late LocalLinkPort port;

  Link remote(String path, String title, {int minute = 0}) => Link.capture(
    url: 'https://atode-test.example/$path',
    title: title,
    savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: minute)),
    source: LinkSource.chromeExtension,
  );

  Future<void> signIn() async {
    expect(
      await h.run(['login', '--token', '--profile', 'mcp']),
      0,
      reason: '${h.err}',
    );
  }

  setUp(() {
    h = Harness();
    port = LocalLinkPort(h.service('mcp'), clock: () => h.now);
  });

  group('GH29-AC8', () {
    test('with no token, the port is not ready, and says how to sign in '
        'the profile', () async {
      await expectLater(
        port.ready(),
        throwsA(
          isA<PortNotReadyException>().having(
            (error) => error.message,
            'message',
            'Atode is not signed in. Run "atode login --token --profile '
                'mcp" in a terminal, then try again.',
          ),
        ),
      );
      expect(h.opens, isEmpty);
      expect(h.opened, isEmpty, reason: 'it opens no browser');
    });

    test('with a token, the port is ready and makes no call', () async {
      await signIn();
      h.opens.clear();
      await port.ready();
      expect(h.opens, isEmpty);
    });

    test(
      'when the token store does not answer, the port is not ready',
      () async {
        await signIn();
        h.vaultFails = true;
        await expectLater(
          port.ready(),
          throwsA(
            isA<PortNotReadyException>().having(
              (error) => error.message,
              'message',
              'The token store did not answer.',
            ),
          ),
        );
      },
    );
  });

  group('GH29-AC3', () {
    setUp(signIn);

    test(
      'save puts the link in the local copy, and the sync sends it',
      () async {
        final saved = await port.save(
          'https://atode-test.example/a?utm_source=x',
          title: 'Alpha',
        );
        expect(saved.created, isTrue);
        expect(port.refOf(saved.link), linkRef(saved.link));
        expect(h.server.states, isEmpty);
        expect(await port.syncAfterWrite(), 'synced');
        final state = h.server.states['https://atode-test.example/a']!;
        expect(state.link.title, 'Alpha');
        expect(state.link.source, LinkSource.manual);

        final again = await port.save('https://atode-test.example/a');
        expect(again.created, isFalse);
        expect(again.link.title, 'Alpha');
      },
    );

    test('with no network the link stays in the queue, and the sync says '
        'failed', () async {
      h.reachable = false;
      await port.save('https://atode-test.example/a');
      expect(await port.syncAfterWrite(), 'failed');
      h.reachable = true;
      expect(await port.syncAfterWrite(), 'synced');
      expect(h.server.states, hasLength(1));
    });

    test(
      'a token that the server refuses gives the sync status refused',
      () async {
        await h.vault.write(
          'mcp',
          'atode_another-synthetic-token-000000000000',
        );
        await port.save('https://atode-test.example/a');
        expect(await port.syncAfterWrite(), 'refused');
      },
    );

    for (final url in [
      'ftp://atode-test.example/a',
      'javascript:alert(1)',
      'x',
      '',
    ]) {
      test('save of "$url" throws FormatException', () async {
        await expectLater(port.save(url), throwsFormatException);
        expect(await port.list(LinkFilter.saved, limit: 10), isEmpty);
      });
    }
  });

  group('GH29-AC4', () {
    setUp(signIn);

    test('refresh gets the links of other clients, at most one time in '
        '30 seconds', () async {
      h.server.put(LinkState.created(remote('a', 'Alpha from the extension')));
      await port.refresh();
      expect(
        (await port.search(
          'alpha EXTENSION',
          limit: 20,
          includeArchived: false,
        )).map((link) => link.url),
        ['https://atode-test.example/a'],
      );

      h.server.put(LinkState.created(remote('b', 'Beta', minute: 1)));
      final calls = h.server.calls;
      h.now = h.now.add(const Duration(seconds: 30));
      await port.refresh();
      expect(h.server.calls, calls, reason: 'the last sync is 30 s old');
      h.now = h.now.add(const Duration(seconds: 1));
      await port.refresh();
      expect(h.server.calls, greaterThan(calls));
      expect(await port.list(LinkFilter.saved, limit: 20), hasLength(2));
    });

    test('reads that come together all wait for the one first sync', () async {
      h.server.put(LinkState.created(remote('a', 'Alpha')));
      final counts = await Future.wait([
        for (var i = 0; i < 3; i++)
          () async {
            await port.refresh();
            return (await port.list(LinkFilter.saved, limit: 20)).length;
          }(),
      ]);
      expect(counts, [1, 1, 1]);
      expect(h.server.pulls, hasLength(1), reason: 'one sync for the three');
    });

    test('when the server refuses the token, a read is not ready and says '
        'to sign in again; after a sign-in it works', () async {
      h.server.put(LinkState.created(remote('a', 'Alpha')));
      await port.refresh();
      await h.vault.write('mcp', 'another-synthetic-token-000000000000');
      h.now = h.now.add(const Duration(minutes: 1));
      final refused = throwsA(
        isA<PortNotReadyException>().having(
          (error) => error.message,
          'message',
          'The server refused the token of Atode. Run "atode login --token '
              '--profile mcp" in a terminal, then try again.',
        ),
      );
      await expectLater(port.refresh(), refused);
      // The next read asks the server again at once, not after 30 s.
      await expectLater(port.refresh(), refused);
      await h.vault.write('mcp', token);
      await port.refresh();
      expect(await port.list(LinkFilter.saved, limit: 20), hasLength(1));
    });

    test('refresh with no network does not throw, and the local copy '
        'answers', () async {
      h.server.put(LinkState.created(remote('a', 'Alpha')));
      await port.refresh();
      h.reachable = false;
      h.now = h.now.add(const Duration(minutes: 5));
      await port.refresh();
      expect(await port.list(LinkFilter.saved, limit: 20), hasLength(1));
    });

    test('a sync after a write also counts as a refresh', () async {
      await port.save('https://atode-test.example/a');
      await port.syncAfterWrite();
      final calls = h.server.calls;
      await port.refresh();
      expect(h.server.calls, calls);
    });

    test('list gives the newest links of a state, up to the limit', () async {
      final at = DateTime.utc(2026, 12, 2);
      h.server
        ..put(LinkState.created(remote('unread', 'U', minute: 3)))
        ..put(LinkState.created(remote('read', 'R', minute: 2).markRead(at)))
        ..put(
          LinkState.created(remote('archived', 'A', minute: 1).archive(at)),
        );
      await port.refresh();
      Future<List<String>> list(LinkFilter filter, {int limit = 20}) async => [
        for (final link in await port.list(filter, limit: limit))
          Uri.parse(link.url).pathSegments.last,
      ];
      expect(await list(LinkFilter.saved), ['unread', 'read']);
      expect(await list(LinkFilter.unread), ['unread']);
      expect(await list(LinkFilter.read), ['read']);
      expect(await list(LinkFilter.archived), ['archived']);
      expect(await list(LinkFilter.saved, limit: 1), ['unread']);
    });
  });

  group('GH29-AC5', () {
    setUp(signIn);

    test('setState changes the link, and the sync sends the change', () async {
      final link = remote('a', 'Alpha');
      h.server.put(LinkState.created(link));
      await port.refresh();
      final ref = linkRef(link);

      expect((await port.setState(ref, LinkChange.read)).isRead, isTrue);
      expect(await port.syncAfterWrite(), 'synced');
      expect(h.server.states[link.normalizedUrl]!.link.isRead, isTrue);

      // A later change wins on the server, so the clock moves.
      h.now = h.now.add(const Duration(seconds: 1));
      expect(
        (await port.setState(link.url, LinkChange.unread)).isRead,
        isFalse,
      );
      h.now = h.now.add(const Duration(seconds: 1));
      expect(
        (await port.setState(ref, LinkChange.archived)).isArchived,
        isTrue,
      );
      await port.syncAfterWrite();
      final stored = h.server.states[link.normalizedUrl]!.link;
      expect(stored.isRead, isFalse);
      expect(stored.isArchived, isTrue);
    });

    test('a ref with no link, and a ref with two links', () async {
      // Two synthetic links whose refs start with the same 4 characters.
      final byPrefix = <String, Link>{};
      late Link first, second;
      for (var i = 0; ; i++) {
        final link = remote('n$i', 'Note $i', minute: i);
        final prefix = linkRef(link).substring(0, 4);
        final other = byPrefix[prefix];
        if (other != null) {
          first = other;
          second = link;
          break;
        }
        byPrefix[prefix] = link;
      }
      h.server
        ..put(LinkState.created(first))
        ..put(LinkState.created(second));
      await port.refresh();

      await expectLater(
        port.setState(linkRef(first).substring(0, 4), LinkChange.read),
        throwsA(
          isA<PortLinkNotUniqueException>().having(
            (error) => error.matches.map((link) => link.url).toSet(),
            'matches',
            {first.url, second.url},
          ),
        ),
      );
      await expectLater(
        port.find('https://atode-test.example/none'),
        throwsA(isA<PortNoSuchLinkException>()),
      );
      expect((await port.find(linkRef(first))).url, first.url);
      expect(
        (await port.list(LinkFilter.read, limit: 10)),
        isEmpty,
        reason: 'nothing changed',
      );
    });
  });
}
