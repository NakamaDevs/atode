import 'dart:convert';

import 'package:atode_admin/src/admin_api.dart';
import 'package:test/test.dart';

typedef Call = ({String method, String path});

void main() {
  late List<Call> calls;
  late Map<String, ({int status, Object? body})> answers;

  HttpAdminApi api() => HttpAdminApi((method, path) async {
    calls.add((method: method, path: path));
    final answer = answers['$method $path'];
    if (answer == null) return (status: 404, body: '{"error":"not_found"}');
    return (status: answer.status, body: jsonEncode(answer.body));
  });

  setUp(() {
    calls = [];
    answers = {};
  });

  test('GH13-AC14: me reads the admin login', () async {
    answers['GET /admin/api/me'] = (
      status: 200,
      body: {'githubLogin': 'grace'},
    );
    expect(await api().me(), 'grace');
  });

  test('GH13-AC6: a 401 is SignedOut, and a 403 is NotAdmin', () async {
    answers['GET /admin/api/me'] = (
      status: 401,
      body: {'error': 'signed_out', 'signIn': '/auth/github/start'},
    );
    await expectLater(api().me(), throwsA(isA<SignedOut>()));
    answers['GET /admin/api/me'] = (status: 403, body: {'error': 'not_admin'});
    await expectLater(api().me(), throwsA(isA<NotAdmin>()));
  });

  test('GH13-AC10: accounts reads one page and its cursor', () async {
    answers['GET /admin/api/accounts'] = (
      status: 200,
      body: {
        'accounts': [
          {
            'id': '00000000-0000-4000-8000-000000000001',
            'githubLogin': 'ada',
            'createdAt': '2026-12-02T00:00:00.000Z',
            'links': 3,
            'clients': 1,
          },
        ],
        'cursor': 'abc',
      },
    );
    answers['GET /admin/api/accounts?cursor=abc'] = (
      status: 200,
      body: {'accounts': <Object>[], 'cursor': null},
    );
    final first = await api().accounts();
    expect(first.cursor, 'abc');
    final row = first.accounts.single;
    expect(row.id, '00000000-0000-4000-8000-000000000001');
    expect(row.login, 'ada');
    expect(row.createdAt, DateTime.utc(2026, 12, 2));
    expect(row.links, 3);
    expect(row.clients, 1);
    final second = await api().accounts(cursor: 'abc');
    expect(second.accounts, isEmpty);
    expect(second.cursor, isNull);
  });

  test('GH13-AC11: clients reads the devices of one account', () async {
    const id = '00000000-0000-4000-8000-000000000001';
    answers['GET /admin/api/accounts/$id/clients'] = (
      status: 200,
      body: {
        'account': {'id': id, 'githubLogin': 'ada'},
        'clients': [
          {
            'id': '00000000-0000-4000-8000-0000000000c1',
            'label': 'Laptop',
            'createdAt': '2026-12-01T12:00:00.000Z',
            'lastUsedAt': null,
            'revokedAt': '2026-12-03T00:00:00.000Z',
          },
        ],
      },
    );
    final clients = await api().clients(id);
    final row = clients.single;
    expect(row.label, 'Laptop');
    expect(row.lastUsedAt, isNull);
    expect(row.revokedAt, DateTime.utc(2026, 12, 3));
  });

  test('GH13-AC12: revoke posts to the revoke route', () async {
    const id = '00000000-0000-4000-8000-0000000000c1';
    answers['POST /admin/api/clients/$id/revoke'] = (
      status: 200,
      body: {
        'client': {
          'id': id,
          'label': 'Laptop',
          'createdAt': '2026-12-01T12:00:00.000Z',
          'lastUsedAt': null,
          'revokedAt': '2026-12-03T00:00:00.000Z',
        },
      },
    );
    final client = await api().revoke(id);
    expect(client.revokedAt, isNotNull);
    expect(calls.last, (method: 'POST', path: '/admin/api/clients/$id/revoke'));
  });

  test('a cursor is sent encoded', () async {
    await expectLater(
      api().accounts(cursor: 'a+b'),
      throwsA(isA<AdminApiError>()),
    );
    expect(calls.single.path, '/admin/api/accounts?cursor=a%2Bb');
  });

  test('any other answer is an AdminApiError', () async {
    await expectLater(api().me(), throwsA(isA<AdminApiError>()));
  });
}
