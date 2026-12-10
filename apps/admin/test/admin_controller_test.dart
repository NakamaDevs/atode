import 'package:atode_admin/src/admin_api.dart';
import 'package:atode_admin/src/admin_controller.dart';
import 'package:test/test.dart';

const _ada = '00000000-0000-4000-8000-000000000001';
const _laptop = '00000000-0000-4000-8000-0000000000c1';

AccountSummary _account(String id, String login) => AccountSummary(
  id: id,
  login: login,
  createdAt: DateTime.utc(2026, 12, 2, 12),
  links: 3,
  clients: 1,
);

AdminClient _client(String id, String label, {DateTime? revoked}) =>
    AdminClient(
      id: id,
      label: label,
      createdAt: DateTime.utc(2026, 12, 1, 12),
      lastUsedAt: null,
      revokedAt: revoked,
    );

class FakeApi implements AdminApi {
  Object? meError;
  Object? nextError;
  final pages = <String?, AccountPage>{};
  final clientsOf = <String, List<AdminClient>>{};
  final calls = <String>[];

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
    return 'grace';
  }

  @override
  Future<AccountPage> accounts({String? cursor}) =>
      _answer('accounts $cursor', () => pages[cursor]!);

  @override
  Future<List<AdminClient>> clients(String accountId) =>
      _answer('clients $accountId', () => clientsOf[accountId]!);

  @override
  Future<AdminClient> revoke(String clientId) =>
      _answer('revoke $clientId', () {
        for (final entry in clientsOf.entries) {
          final list = entry.value;
          final i = list.indexWhere((c) => c.id == clientId);
          if (i >= 0) {
            list[i] = _client(
              clientId,
              list[i].label,
              revoked: DateTime.utc(2026, 12, 9, 12),
            );
            return list[i];
          }
        }
        throw const AdminApiError(404);
      });
}

void main() {
  late FakeApi api;
  late AdminController c;

  setUp(() {
    api = FakeApi()
      ..pages[null] = AccountPage([_account(_ada, 'ada')], 'next')
      ..pages['next'] = AccountPage([
        _account('00000000-0000-4000-8000-000000000002', 'bob'),
      ], null)
      ..clientsOf[_ada] = [_client(_laptop, 'Laptop')];
    c = AdminController(api);
  });

  test('GH13-AC14: a signed-out admin sees the sign-in', () async {
    api.meError = const SignedOut();
    await c.start();
    expect(c.phase, AdminPhase.signedOut);
    expect(c.notice, isNull);
    expect(c.accounts, isEmpty);
  });

  test('GH13-AC14: an admin sees the first page of accounts', () async {
    await c.start();
    expect(c.phase, AdminPhase.signedIn);
    expect(c.login, 'grace');
    expect([for (final a in c.accounts) a.login], ['ada']);
    expect(c.hasMore, isTrue);
    await c.loadMore();
    expect([for (final a in c.accounts) a.login], ['ada', 'bob']);
    expect(c.hasMore, isFalse);
  });

  test(
    'GH13-AC15: signin=not-admin shows the notice and no account data',
    () async {
      api.meError = const SignedOut();
      await c.start(signin: 'not-admin');
      expect(c.phase, AdminPhase.signedOut);
      expect(c.notice, 'This account is not an admin.');
      expect(c.accounts, isEmpty);
      expect(api.calls, ['me']);
    },
  );

  test('GH13-AC7: a 403 shows the notice and no account data', () async {
    api.meError = const NotAdmin();
    await c.start();
    expect(c.phase, AdminPhase.notAdmin);
    expect(c.notice, 'This account is not an admin.');
    expect(c.accounts, isEmpty);
  });

  test('a failed sign-in shows its notice', () async {
    api.meError = const SignedOut();
    await c.start(signin: 'failed');
    expect(c.notice, 'Sign-in with GitHub failed. Try again.');
  });

  test('GH13-AC16: open an account, confirm, and revoke a device', () async {
    await c.start();
    await c.open(c.accounts.single);
    expect(c.opened!.login, 'ada');
    expect([for (final d in c.devices) d.label], ['Laptop']);
    expect(c.devices.single.revoked, isFalse);

    c.ask(_laptop);
    expect(c.confirming, _laptop);
    expect(api.calls, isNot(contains('revoke $_laptop')));
    c.cancel();
    expect(c.confirming, isNull);

    c.ask(_laptop);
    await c.confirm();
    expect(api.calls, contains('revoke $_laptop'));
    expect(c.confirming, isNull);
    expect(c.devices.single.revoked, isTrue);
    expect(c.devices.single.revokedText, '2026-12-09');

    c.back();
    expect(c.opened, isNull);
    expect(c.devices, isEmpty);
  });

  test(
    'a session that ends during a call signs out and drops the data',
    () async {
      await c.start();
      api.nextError = const SignedOut();
      await c.open(c.accounts.single);
      expect(c.phase, AdminPhase.signedOut);
      expect(c.accounts, isEmpty);
      expect(c.opened, isNull);
    },
  );

  test('another failure keeps the page and shows a notice', () async {
    await c.start();
    api.nextError = const AdminApiError(500);
    await c.loadMore();
    expect(c.phase, AdminPhase.signedIn);
    expect(
      c.notice,
      'The server did not answer. Reload the page to try again.',
    );
    expect(c.busy, isFalse);
  });

  test('onChange runs after each change', () async {
    var changes = 0;
    c.onChange = () => changes++;
    await c.start();
    expect(changes, greaterThan(0));
  });
}
