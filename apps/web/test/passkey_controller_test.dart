@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/passkey_api.dart';
import 'package:test/test.dart';

final _id1 = UuidValue.fromString('00000000-0000-4000-8000-000000000001');

class FakeAccount implements AccountApi {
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

  @override
  Future<LinkPage> archivedPage(String? cursor, int limit) async =>
      LinkPage(links: [], cursor: '', hasMore: false);

  @override
  Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls) async =>
      [];

  bool signedIn = false;
  Object? meError;
  List<ClientInfo> clients = [];

  @override
  Future<String> me() async {
    if (meError != null) throw meError!;
    if (!signedIn) throw const SessionEnded();
    return 'Ada';
  }

  @override
  Future<List<LinkData>> recentLinks(int limit) async => const [];

  @override
  Future<List<ClientInfo>> listClients() async => clients;

  @override
  Future<List<BackupReportInfo>> listBackupReports() async => const [];

  @override
  Future<NewClientToken> createClient(String label) =>
      throw UnimplementedError();

  @override
  Future<NewClientToken> rotateToken(UuidValue clientId) =>
      throw UnimplementedError();

  @override
  Future<void> revokeClient(UuidValue clientId) => throw UnimplementedError();
}

class FakePasskeys implements PasskeyApi {
  FakePasskeys(this.account);

  final FakeAccount account;
  final calls = <String>[];
  Object? error;
  bool gitHub = false;
  List<PasskeyInfo> passkeys = [];
  var codes = 0;

  @override
  bool supported = true;

  T _answer<T>(String call, T Function() body) {
    calls.add(call);
    final failure = error;
    if (failure != null) {
      error = null;
      throw failure;
    }
    return body();
  }

  PasskeyInfo _new(String label) => PasskeyInfo(
    id: UuidValue.fromString(
      '00000000-0000-4000-8000-00000000000${passkeys.length + 1}',
    ),
    label: label,
    createdAt: DateTime.utc(2026, 12, 1, 12),
    synced: passkeys.isEmpty,
  );

  @override
  Future<void> signIn() async => _answer('signIn', () {
    account.signedIn = true;
  });

  @override
  Future<String?> register({
    String? invite,
    String? displayName,
    String? recoveryCode,
  }) async => _answer(
    'register(invite: $invite, name: $displayName, code: $recoveryCode)',
    () {
      account.signedIn = true;
      passkeys = [...passkeys, _new('Passkey')];
      return invite != null || recoveryCode != null ? 'CODE-${codes++}' : null;
    },
  );

  @override
  Future<bool> hasGitHub() async => gitHub;

  @override
  Future<List<PasskeyInfo>> list() async => passkeys;

  @override
  Future<void> rename(UuidValue id, String label) async =>
      _answer('rename($label)', () {
        passkeys = [
          for (final p in passkeys) p.id == id ? p.copyWith(label: label) : p,
        ];
      });

  @override
  Future<void> delete(UuidValue id) async => _answer('delete', () {
    passkeys = [
      for (final p in passkeys)
        if (p.id != id) p,
    ];
  });

  @override
  Future<String> newRecoveryCode() async =>
      _answer('newRecoveryCode', () => 'CODE-${codes++}');
}

void main() {
  late FakeAccount account;
  late FakePasskeys passkeys;
  late AppController controller;
  late List<String> addresses;
  late List<String> copied;

  setUp(() {
    account = FakeAccount();
    passkeys = FakePasskeys(account);
    addresses = [];
    copied = [];
    controller = AppController(
      account,
      passkeys: passkeys,
      go: addresses.add,
      copyText: (text) async => copied.add(text),
    );
  });

  group('GH53-AC14 sign in with a passkey', () {
    test('loads the account after the sign-in', () async {
      await controller.start();
      expect(controller.phase, Phase.signedOut);
      expect(controller.passkeysOffered, isTrue);
      await controller.signInWithPasskey();
      expect(controller.phase, Phase.signedIn);
      expect(controller.login, 'Ada');
      expect(controller.notice, isNull);
      await controller.showAddress('', '#settings');
      expect(controller.hasGitHub, isFalse);
    });

    test('a failure shows its message and stays signed out', () async {
      await controller.start();
      passkeys.error = const PasskeyFailed('This passkey did not work.');
      await controller.signInWithPasskey();
      expect(controller.phase, Phase.signedOut);
      expect(controller.notice, 'This passkey did not work.');
      expect(controller.busy, isFalse);
    });

    test('a closed prompt shows nothing', () async {
      await controller.start();
      passkeys.error = const PasskeyCanceled();
      await controller.signInWithPasskey();
      expect(controller.phase, Phase.signedOut);
      expect(controller.notice, isNull);
    });

    test('with no passkey API the app offers GitHub only', () async {
      final plain = AppController(account);
      await plain.start();
      expect(plain.passkeysOffered, isFalse);
    });
  });

  group('GH53-AC11 an invite link', () {
    test('shows the invite page, and does not ask the server who the '
        'person is', () async {
      await controller.start(path: '/invite', fragment: '#the-code');
      expect(controller.phase, Phase.invite);
      expect(passkeys.calls, isEmpty);
      // The code leaves the address bar at once.
      expect(addresses, ['/invite']);
    });

    test('makes the account, shows the recovery code one time, and goes '
        'to the app', () async {
      await controller.start(path: '/invite', fragment: '#the-code');
      await controller.acceptInvite('  Ada  ');
      expect(passkeys.calls, [
        'register(invite: the-code, name: Ada, code: null)',
      ]);
      expect(controller.phase, Phase.signedIn);
      expect(controller.shownRecoveryCode, 'CODE-0');
      expect(addresses.last, '/');
      await controller.showAddress('', '#settings');
      expect(controller.shownRecoveryCode, 'CODE-0');
      expect(controller.passkeys.single.label, 'Passkey');

      await controller.copyRecoveryCode();
      expect(copied, ['CODE-0']);
      expect(controller.recoveryCopied, isTrue);
      controller.closeRecoveryCode();
      expect(controller.shownRecoveryCode, isNull);
    });

    test('needs a name', () async {
      await controller.start(path: '/invite', fragment: '#the-code');
      await controller.acceptInvite('   ');
      expect(passkeys.calls, isEmpty);
      expect(controller.notice, contains('name'));
      expect(controller.phase, Phase.invite);
    });

    test('a link with no code does not work', () async {
      await controller.start(path: '/invite');
      expect(controller.phase, Phase.signedOut);
      expect(controller.notice, 'This invite does not work.');
    });

    test('a refused invite stays on the page with the message', () async {
      await controller.start(path: '/invite', fragment: '#the-code');
      passkeys.error = const PasskeyFailed('This invite does not work.');
      await controller.acceptInvite('Ada');
      expect(controller.phase, Phase.invite);
      expect(controller.notice, 'This invite does not work.');
    });
  });

  group('GH53-AC17 the recovery code', () {
    test('adds a passkey and shows the new code', () async {
      await controller.start(path: '/recover');
      expect(controller.phase, Phase.recover);
      await controller.recover(' aaaaa-bbbbb-ccccc-ddddd ');
      expect(passkeys.calls, [
        'register(invite: null, name: null, code: aaaaa-bbbbb-ccccc-ddddd)',
      ]);
      expect(controller.phase, Phase.signedIn);
      expect(controller.shownRecoveryCode, 'CODE-0');
      expect(addresses.last, '/');
    });

    test('keeps the new code when the load after it fails', () async {
      await controller.start(path: '/recover');
      account.meError = StateError('no network');
      await controller.recover('aaaaa-bbbbb-ccccc-ddddd');
      // The old code is used up. The view shows the new one in each phase.
      expect(controller.shownRecoveryCode, 'CODE-0');
      expect(controller.notice, isNotNull);
    });

    test('needs a code', () async {
      await controller.start(path: '/recover');
      await controller.recover('');
      expect(passkeys.calls, isEmpty);
      expect(controller.notice, contains('recovery code'));
    });

    test('a signed-in person makes a new code', () async {
      account.signedIn = true;
      await controller.start(fragment: '#settings');
      await controller.newRecoveryCode();
      expect(controller.shownRecoveryCode, 'CODE-0');
    });
  });

  group('GH53-AC15 the passkey list', () {
    setUp(() async {
      account.signedIn = true;
      passkeys.passkeys = [
        PasskeyInfo(
          id: _id1,
          label: 'Mac',
          createdAt: DateTime.utc(2026, 12, 1, 12),
          lastUsedAt: DateTime.utc(2026, 12, 3, 12),
          synced: true,
        ),
      ];
      await controller.start(fragment: '#settings');
    });

    test('shows each passkey with its dates and where it is', () {
      final row = controller.passkeys.single;
      expect(row.label, 'Mac');
      expect(row.created, '2026-12-01');
      expect(row.lastUsed, '2026-12-03');
      expect(row.where, 'synced');
    });

    test('adds a passkey of this device', () async {
      await controller.addPasskey();
      expect(controller.passkeys, hasLength(2));
      expect(controller.passkeys.last.where, 'this device only');
      expect(controller.passkeys.last.lastUsed, 'never');
      expect(controller.shownRecoveryCode, isNull);
    });

    test('renames a passkey', () async {
      controller.startRename(_id1);
      expect(controller.renaming, _id1);
      await controller.renamePasskey(' Laptop ');
      expect(passkeys.calls, ['rename(Laptop)']);
      expect(controller.passkeys.single.label, 'Laptop');
      expect(controller.renaming, isNull);
    });

    test('deletes a passkey after a confirmation', () async {
      await controller.addPasskey();
      controller.askDeletePasskey(_id1);
      expect(controller.deleting, _id1);
      expect(passkeys.calls, isNot(contains('delete')));
      await controller.confirmDeletePasskey();
      expect(controller.passkeys, hasLength(1));
      expect(controller.deleting, isNull);
    });

    test('shows the reason when the server keeps the last passkey', () async {
      controller.askDeletePasskey(_id1);
      passkeys.error = const ApiRefused(
        'This is the only way to sign in. Add another passkey or GitHub '
        'first.',
      );
      await controller.confirmDeletePasskey();
      expect(controller.notice, contains('only way to sign in'));
      expect(controller.passkeys, hasLength(1));
    });

    test('GH53-AC16 offers GitHub only to an account with no GitHub', () {
      expect(controller.hasGitHub, isFalse);
    });
  });

  group('GH53-AC16 the result of the GitHub link', () {
    test('linked', () async {
      account.signedIn = true;
      passkeys.gitHub = true;
      await controller.start(github: 'linked');
      expect(controller.notice, 'GitHub sign-in is added to this account.');
      await controller.showAddress('', '#settings');
      expect(controller.hasGitHub, isTrue);
    });

    test('in use', () async {
      account.signedIn = true;
      await controller.start(github: 'in-use');
      expect(controller.notice, contains('another Atode account'));
    });
  });

  group('GH53-AC27 the device list', () {
    test('names how each device signed in', () async {
      account
        ..signedIn = true
        ..clients = [
          ClientInfo(
            id: _id1,
            label: 'Chrome on macOS',
            createdAt: DateTime.utc(2026, 12, 1, 12),
            kind: 'atode-chrome-extension',
            method: 'passkey',
          ),
          ClientInfo(
            id: _id1,
            label: 'Old',
            createdAt: DateTime.utc(2026, 12, 1, 12),
          ),
        ];
      await controller.start(fragment: '#settings');
      expect(controller.clients.first.signIn, 'passkey');
      expect(controller.clients.first.canRotate, isFalse);
      expect(controller.clients.last.signIn, 'token');
      expect(controller.clients.last.canRotate, isTrue);
    });
  });
}
