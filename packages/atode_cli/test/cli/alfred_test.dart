import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'harness.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());

  Link remote(int i, {String? title, String? url}) => Link.capture(
    url: url ?? 'https://example.com/$i',
    title: title ?? 'Link $i',
    savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: i)),
    source: LinkSource.chromeExtension,
  );

  Future<void> seed(Iterable<Link> links) async {
    for (final link in links) {
      h.server.put(LinkState.created(link));
    }
    await h.signIn();
    expect(await h.run(['sync']), 0, reason: '${h.err}');
  }

  /// Runs `alfred search` and returns the Script Filter document.
  Future<Map<String, Object?>> search(String query) async {
    expect(await h.run(['alfred', 'search', '--', query]), 0);
    expect('${h.err}', isEmpty);
    return jsonDecode('${h.out}') as Map<String, Object?>;
  }

  List<Map<String, Object?>> items(Map<String, Object?> document) =>
      (document['items']! as List).cast<Map<String, Object?>>();

  group('alfred search', () {
    test('GH28-AC3: prints one Script Filter item for each match', () async {
      await seed([
        remote(1, title: 'Dart news'),
        remote(2, title: 'Other'),
        remote(3, title: 'More Dart', url: 'https://dart.example/a?b=1'),
      ]);
      final document = await search('dart');
      expect(document['skipknowledge'], isTrue);
      expect(items(document), [
        {
          'title': 'More Dart',
          'subtitle': 'https://dart.example/a?b=1',
          'arg': 'https://dart.example/a?b=1',
          'quicklookurl': 'https://dart.example/a?b=1',
          'valid': true,
          'text': {
            'copy': 'https://dart.example/a?b=1',
            'largetype': 'https://dart.example/a?b=1',
          },
          'variables': {'action': 'open'},
          'mods': {
            'cmd': {
              'subtitle': 'Mark as read',
              'arg': 'https://dart.example/a?b=1',
              'valid': true,
              'variables': {'action': 'read'},
            },
            'alt': {
              'subtitle': 'Archive',
              'arg': 'https://dart.example/a?b=1',
              'valid': true,
              'variables': {'action': 'archive'},
            },
          },
        },
        isA<Map<String, Object?>>().having(
          (item) => item['title'],
          'title',
          'Dart news',
        ),
      ]);
    });

    test('GH28-AC3: gives at most 30 items, newest first', () async {
      await seed([for (var i = 0; i < 40; i++) remote(i)]);
      final found = items(await search('link'));
      expect(found, hasLength(30));
      expect(found.first['title'], 'Link 39');
    });

    test('GH28-AC3: no words gives the newest links', () async {
      await seed([for (var i = 0; i < 3; i++) remote(i)]);
      expect(await h.run(['alfred', 'search']), 0);
      final found = items(jsonDecode('${h.out}') as Map<String, Object?>);
      expect(found.map((item) => item['title']), [
        'Link 2',
        'Link 1',
        'Link 0',
      ]);
    });

    test('GH28-AC3: no match gives one item that Enter does not use', () async {
      await seed([remote(1)]);
      expect(items(await search('nothing-has-this')), [
        {
          'title': 'No links match',
          'subtitle': 'Atode searches the title and the URL.',
          'valid': false,
        },
      ]);
    });

    test('GH28-AC3: a word that starts with "-" is a word', () async {
      await seed([remote(1, title: 'a -dash title')]);
      expect(items(await search('-dash')).single['title'], 'a -dash title');
    });

    test('GH28-AC3: a title cannot put control characters in the item, and '
        'a link with no title shows "(no title)"', () async {
      await seed([
        remote(1, title: 'bad\u001b[31m\u202etitle'),
        remote(2, title: ''),
      ]);
      final found = items(await search('example.com'));
      expect(found[0]['title'], '(no title)');
      expect(found[1]['title'], 'bad [31m title');
      expect('${h.out}', isNot(contains('\u202e')));
    });

    test('GH28-AC4: with no token, the one item signs in', () async {
      expect(items(await search('dart')), [
        {
          'title': 'Sign in to Atode',
          'subtitle': 'Press Enter, then paste the token of a client.',
          'arg': '',
          'valid': true,
          'variables': {'action': 'login'},
        },
      ]);
    });

    test('a token store that does not answer gives one item, exit 0', () async {
      await seed([remote(1)]);
      h.vaultFails = true;
      final found = items(await search('link'));
      expect(found.single['title'], 'Atode cannot read its token');
      expect(found.single['valid'], isFalse);
    });

    test('GH28-AC5: makes no call to the server', () async {
      await seed([remote(1)]);
      final before = h.opens.length;
      await search('link');
      expect(h.opens, hasLength(before));
    });

    test('GH28-AC5: 10,000 links answer in under 2 seconds here', () async {
      await seed([for (var i = 0; i < 10000; i++) remote(i)]);
      final watch = Stopwatch()..start();
      final found = items(await search('link 99'));
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(found, hasLength(30));
    });
  });

  group('alfred save', () {
    test('GH28-AC8: saves the typed URL and says "Saved"', () async {
      await h.signIn();
      expect(await h.run(['alfred', 'save', '--', 'https://a.example/x']), 0);
      expect('${h.out}', 'Saved\n');
      expect(h.server.states.keys, ['https://a.example/x']);
      expect(h.server.states.values.single.link.source, LinkSource.manual);
    });

    test('GH28-AC8: with no URL, saves the frontmost tab with its '
        'title', () async {
      await h.signIn();
      final tab = jsonEncode({'url': 'https://b.example/', 'title': 'B page'});
      expect(await h.run(['alfred', 'save', '--front-tab', tab]), 0);
      expect('${h.out}', 'Saved\n');
      expect(h.server.states.values.single.link.title, 'B page');
    });

    test('GH28-AC8: a typed URL wins over the frontmost tab', () async {
      await h.signIn();
      final tab = jsonEncode({'url': 'https://b.example/', 'title': 'B page'});
      await h.run(['alfred', 'save', '--front-tab', tab, 'https://c.example/']);
      expect(h.server.states.keys, ['https://c.example/']);
      expect(h.server.states.values.single.link.title, '');
    });

    test('GH28-AC8: with no network, says "Saved; will sync later"', () async {
      await h.signIn();
      h.reachable = false;
      expect(await h.run(['alfred', 'save', 'https://a.example/x']), 0);
      expect('${h.out}', 'Saved; will sync later\n');
      h.reachable = true;
      expect(await h.run(['sync']), 0);
      expect(h.server.states.keys, ['https://a.example/x']);
    });

    test('GH28-AC8: a link that is saved already says so', () async {
      await h.signIn();
      await h.run(['alfred', 'save', 'https://a.example/x']);
      await h.run(['alfred', 'save', 'https://a.example/x']);
      expect('${h.out}', 'Already saved\n');
    });

    test('GH28-AC8, GH28-AC7: no URL, an empty tab, or tab text that is '
        'not JSON says "No link to save"', () async {
      await h.signIn();
      for (final arguments in [
        ['alfred', 'save'],
        ['alfred', 'save', '--', ''],
        ['alfred', 'save', '--front-tab', '{}'],
        ['alfred', 'save', '--front-tab', ''],
        ['alfred', 'save', '--front-tab', 'not json'],
        ['alfred', 'save', '--front-tab', '[1]'],
        ['alfred', 'save', '--front-tab', '{"url":5}'],
      ]) {
        expect(await h.run(arguments), 0, reason: '$arguments');
        expect('${h.out}', 'No link to save\n', reason: '$arguments');
      }
      expect(h.server.states, isEmpty);
    });

    test('GH28-AC8: a URL that is not http or https is not saved', () async {
      await h.signIn();
      final tab = jsonEncode({'url': 'chrome://settings', 'title': 'S'});
      expect(await h.run(['alfred', 'save', '--front-tab', tab]), 0);
      expect('${h.out}', 'Atode saves only http and https links\n');
      expect(await h.run(['alfred', 'save', 'not a url']), 0);
      expect('${h.out}', 'Atode saves only http and https links\n');
    });

    test('GH28-AC4: with no token, the link is saved in the local copy and '
        'the text names atode-login', () async {
      expect(await h.run(['alfred', 'save', 'https://a.example/x']), 0);
      expect('${h.out}', 'Saved; run atode-login to sync\n');
      expect(h.server.states, isEmpty);
    });
  });

  group('alfred sync', () {
    Future<int> syncs() async {
      final before = h.opens.length;
      expect(await h.run(['alfred', 'sync']), 0);
      expect('${h.out}${h.err}', isEmpty);
      return h.opens.length - before;
    }

    test('GH28-AC6: syncs when the last run started more than 10 minutes '
        'ago, and not before', () async {
      await h.signIn();
      h.server.put(LinkState.created(remote(1)));
      expect(await syncs(), 1);
      expect(items(await search('link')), hasLength(1));

      h.now = h.now.add(const Duration(minutes: 9, seconds: 59));
      expect(await syncs(), 0);
      h.now = h.now.add(const Duration(seconds: 2));
      expect(await syncs(), 1);
    });

    test('GH28-AC6: a run that failed is not tried again for 10 '
        'minutes', () async {
      await h.signIn();
      h.reachable = false;
      expect(await syncs(), 1);
      expect(await syncs(), 0);
    });

    test('GH28-AC6: with no token, it does nothing', () async {
      expect(await syncs(), 0);
    });

    test('GH28-AC6: a damaged time is the same as no time', () async {
      await h.signIn();
      await h.area().set('atode.alfred.v1', {'syncStartedAt': 'yesterday'});
      expect(await syncs(), 1);
    });
  });

  test('alfred with no action, or an unknown one, is a usage error', () async {
    expect(await h.run(['alfred']), 1);
    expect(await h.run(['alfred', 'dance']), 1);
    expect(await h.run(['alfred', 'sync', 'more']), 1);
  });

  test('GH28-AC2: the commands use the profile that --profile names', () async {
    expect(
      await h.run([
        '--profile',
        'alfred',
        'alfred',
        'save',
        'https://a.example/',
      ]),
      0,
    );
    expect(h.areas.keys, ['alfred']);
  });
}
