import 'dart:convert';

import 'package:test/test.dart';

import 'harness.dart';

/// `atode delete-account` opens the deletion page of the server. The page
/// asks for the web sign-in and the typed account name; the CLI deletes
/// nothing itself. All data is synthetic.
void main() {
  late Harness h;

  setUp(() => h = Harness());

  test('opens the deletion page of the signed-in server', () async {
    await h.signIn();
    h.out = StringBuffer();
    expect(await h.run(['delete-account']), 0, reason: '${h.err}');
    expect(h.opened, ['https://atode.nakamadevs.com/delete-account']);
    expect('${h.out}', contains('confirm'));
  });

  test('follows a self-hosted server', () async {
    expect(
      await h.run(['login', '--token', '--server', 'http://localhost:8190']),
      0,
      reason: '${h.err}',
    );
    expect(await h.run(['delete-account']), 0, reason: '${h.err}');
    expect(h.opened.last, 'http://localhost:8190/delete-account');
  });

  test('--no-browser prints the address and opens nothing', () async {
    await h.signIn();
    h.out = StringBuffer();
    expect(await h.run(['delete-account', '--no-browser']), 0);
    expect(h.opened, isEmpty);
    expect('${h.out}', contains('https://atode.nakamadevs.com/delete-account'));
  });

  test('--json gives the address', () async {
    await h.signIn();
    h.out = StringBuffer();
    expect(await h.run(['--json', 'delete-account', '--no-browser']), 0);
    final document = jsonDecode('${h.out}') as Map<String, Object?>;
    expect(document['url'], 'https://atode.nakamadevs.com/delete-account');
  });

  test('with no sign-in it is exit 2 and opens nothing', () async {
    expect(await h.run(['delete-account']), 2);
    expect(h.opened, isEmpty);
    expect('${h.err}', contains('atode login'));
  });
}
