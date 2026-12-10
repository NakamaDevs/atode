import 'dart:convert';

import 'package:atode_admin/src/admin_api.dart';
import 'package:atode_admin/src/admin_controller.dart';
import 'package:test/test.dart';

const _ada = '00000000-0000-4000-8000-000000000001';
const _inviteId = '00000000-0000-4000-8000-0000000000e1';

Invite _invite(String id, {String state = 'open', String note = 'For Ada'}) =>
    Invite(
      id: id,
      note: note,
      accountId: null,
      createdAt: DateTime.utc(2026, 12, 1, 12),
      expiresAt: DateTime.utc(2026, 12, 8, 12),
      state: state,
    );

class FakeApi implements AdminApi, InviteApi {
  final calls = <String>[];
  var invites = <Invite>[];
  Object? nextError;

  @override
  Future<String> me() async => 'grace';

  @override
  Future<AccountPage> accounts({String? cursor}) async => AccountPage([
    AccountSummary(
      id: _ada,
      login: '',
      displayName: 'Ada',
      createdAt: DateTime.utc(2026, 12, 2, 12),
      links: 0,
      clients: 0,
    ),
  ], null);

  @override
  Future<List<AdminClient>> clients(String accountId) async => const [];

  @override
  Future<AdminClient> revoke(String clientId) => throw UnimplementedError();

  @override
  Future<List<Invite>> listInvites() async {
    calls.add('list');
    return invites;
  }

  @override
  Future<NewInviteLink> createInvite(String note, {String? accountId}) async {
    calls.add('create "$note" $accountId');
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    final invite = _invite(_inviteId, note: note);
    invites = [invite, ...invites];
    return NewInviteLink(invite, 'https://atode.example/invite#code');
  }

  @override
  Future<Invite> cancelInvite(String id) async {
    calls.add('cancel $id');
    invites = [
      for (final i in invites) i.id == id ? _invite(id, state: 'canceled') : i,
    ];
    return invites.firstWhere((i) => i.id == id);
  }
}

void main() {
  group('GH53-AC12 the invite calls', () {
    test('send the note as JSON and read the link', () async {
      final sent = <(String, String)>[];
      final api = HttpAdminApi(
        (method, path) async => (
          status: 200,
          body: jsonEncode({
            'invites': [
              {
                'id': _inviteId,
                'note': 'For Ada',
                'accountId': null,
                'createdAt': '2026-12-01T12:00:00.000Z',
                'expiresAt': '2026-12-08T12:00:00.000Z',
                'state': 'used',
              },
            ],
          }),
        ),
        sendJson: (path, body) async {
          sent.add((path, body));
          return (
            status: 200,
            body: jsonEncode({
              'invite': {
                'id': _inviteId,
                'note': 'For Ada',
                'accountId': _ada,
                'createdAt': '2026-12-01T12:00:00.000Z',
                'expiresAt': '2026-12-08T12:00:00.000Z',
                'state': 'open',
              },
              'link': 'https://atode.example/invite#code',
            }),
          );
        },
      );
      final made = await api.createInvite('For Ada', accountId: _ada);
      expect(sent.single.$1, '/admin/api/invites');
      expect(jsonDecode(sent.single.$2), {
        'note': 'For Ada',
        'accountId': _ada,
      });
      expect(made.link, 'https://atode.example/invite#code');
      expect(made.invite.accountId, _ada);
      expect(made.invite.expiresAt, DateTime.utc(2026, 12, 8, 12));
      expect((await api.listInvites()).single.state, 'used');
    });

    test('with no JSON transport the calls fail closed', () async {
      final api = HttpAdminApi((method, path) async => (status: 200, body: ''));
      await expectLater(api.createInvite('x'), throwsA(isA<AdminApiError>()));
    });
  });

  group('GH53-AC12 the invite screen', () {
    late FakeApi api;
    late AdminController c;
    late List<String> copied;

    setUp(() async {
      api = FakeApi()..invites = [_invite('old', state: 'used', note: 'Old')];
      copied = [];
      c = AdminController(
        api,
        invites: api,
        copyText: (text) async => copied.add(text),
      );
      await c.start();
    });

    test('lists the invites with their state, and never a code', () {
      expect(c.invitesOffered, isTrue);
      final row = c.invites.single;
      expect(row.note, 'Old');
      expect(row.created, '2026-12-01');
      expect(row.ends, '2026-12-08');
      expect(row.state, 'used');
      expect(row.canCancel, isFalse);
    });

    test('makes an invite, shows the link one time, and copies it', () async {
      await c.createInvite('  For Ada ');
      expect(api.calls, contains('create "For Ada" null'));
      expect(c.shownLink, 'https://atode.example/invite#code');
      expect(c.shownLinkFor, 'For Ada');
      expect(c.invites.first.canCancel, isTrue);
      await c.copyLink();
      expect(copied, ['https://atode.example/invite#code']);
      expect(c.linkCopied, isTrue);
      c.closeLink();
      expect(c.shownLink, isNull);
    });

    test('cancels an open invite after a confirmation', () async {
      await c.createInvite('For Ada');
      c.askCancelInvite(_inviteId);
      expect(api.calls, isNot(contains('cancel $_inviteId')));
      await c.confirmCancelInvite();
      expect(c.invites.first.state, 'canceled');
      expect(c.cancelingInvite, isNull);
    });

    test('a failed call shows a notice and no link', () async {
      api.nextError = const AdminApiError(500);
      await c.createInvite('For Ada');
      expect(c.shownLink, isNull);
      expect(c.notice, isNotNull);
    });

    test('GH53-AC13 makes a recovery link for the opened account', () async {
      expect(c.accounts.single.login, 'Ada');
      await c.open(c.accounts.single);
      await c.createRecoveryInvite();
      expect(api.calls, contains('create "Recovery for Ada" $_ada'));
      expect(c.shownLink, isNotNull);
      expect(c.shownLinkFor, 'Recovery for Ada');
    });

    test('with no invite API the screen is not offered', () async {
      final plain = AdminController(api);
      await plain.start();
      expect(plain.invitesOffered, isFalse);
      expect(plain.invites, isEmpty);
    });
  });
}
