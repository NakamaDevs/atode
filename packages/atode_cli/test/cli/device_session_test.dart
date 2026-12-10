import 'dart:io';

import 'package:atode_cli/src/atode_service.dart';
import 'package:atode_cli/src/vault/token_vault.dart';
import 'package:atode_cli/src/vault/vault_credential_store.dart';
import 'package:atode_client/atode_client.dart' show DeviceCredential;
import 'package:test/test.dart';

import 'harness.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness()..trades = true);

  Future<DeviceCredential?> stored([String profile = 'default']) async =>
      DeviceCredential.decode(await h.vault.read(profile));

  group('GH54-AC32: login trades the pasted token', () {
    test('the vault holds the pair, and no output holds a token', () async {
      expect(await h.run(['login', '--token']), 0);
      final credential = (await stored())!;
      expect(credential.rotates, isTrue);
      expect(credential.token, h.tradedTokens.single);
      expect(credential.accessToken, isNotNull);
      final printed = '${h.out}${h.err}';
      expect(printed, isNot(contains('atode_')));
    });

    test('the next command uses the stored pair', () async {
      await h.run(['login', '--token']);
      expect(await h.run(['whoami']), 0, reason: '${h.err}');
      expect(await h.run(['sync']), 0, reason: '${h.err}');
      expect(h.tradedTokens, hasLength(1));
    });
  });

  test('a login whose check fails after the trade keeps the pair', () async {
    h.failsAfterTrade = 503;
    expect(await h.run(['login', '--token']), 0, reason: '${h.err}');
    expect((await stored())!.token, h.tradedTokens.single);
    expect(await h.run(['whoami']), 0, reason: '${h.err}');
  });

  test('logout waits for the lock of the credentials', () async {
    await h.run(['login', '--token']);
    final service = h.service('default');
    final order = <String>[];
    final held = service.credentials.locked(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      order.add('refresh done');
    });
    final out = service.signOut().then((_) => order.add('signed out'));
    await Future.wait([held, out]);
    expect(order, ['refresh done', 'signed out']);
    expect(await stored(), isNull);
  });

  test('GH54-AC33: a profile with a token from an earlier version trades at '
      'its next call', () async {
    h.trades = false;
    await h.run(['login', '--token']);
    expect((await stored())!.rotates, isFalse);
    h.trades = true;
    expect(await h.run(['sync']), 0);
    expect((await stored())!.rotates, isTrue);
    expect('${h.out}${h.err}', isNot(contains('atode_')));
  });

  test('GH54-AC35: with ATODE_TOKEN there is no trade and nothing is '
      'stored', () async {
    h.environment['ATODE_TOKEN'] = token;
    h.pasted = null;
    expect(await h.run(['login', '--token']), 0);
    expect(await h.run(['sync']), 0);
    expect(h.tradedTokens, isEmpty);
    expect(await h.vault.read('default'), isNull);
  });

  group('GH54-AC36: the mark of the credentials', () {
    const id = '0123456789abcdef0123456789abcdef';

    test('stays the same after a rotation', () {
      final before = DeviceCredential(token: 'atode_rt_$id${'a' * 43}');
      final after = DeviceCredential(token: 'atode_rt_$id${'b' * 43}');
      expect(credentialMark(before), '01234567');
      expect(credentialMark(after), '01234567');
    });

    test('of a token that does not rotate is 8 characters of its hash', () {
      final mark = credentialMark(const DeviceCredential(token: token));
      expect(mark, matches(RegExp(r'^[0-9a-f]{8}$')));
      expect(token, isNot(contains(mark)));
    });
  });

  group('the credential store of a profile', () {
    late Directory folder;
    late MemoryVault vault;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('atode-auth-');
      addTearDown(() => folder.deleteSync(recursive: true));
      vault = MemoryVault();
    });

    test('reads a bare token of an earlier version', () async {
      await vault.write('p', token);
      final store = VaultCredentialStore(vault, 'p');
      expect((await store.read())!.token, token);
      expect(store.canWrite, isTrue);
    });

    test('writes the pair as one entry of the profile', () async {
      final store = VaultCredentialStore(vault, 'p');
      await store.write(
        DeviceCredential(
          token: 'atode_rt_x',
          accessToken: 'atode_at_x',
          accessUntil: DateTime.utc(2026, 12, 10, 13),
        ),
      );
      final back = (await VaultCredentialStore(vault, 'p').read())!;
      expect(back.token, 'atode_rt_x');
      expect(back.accessToken, 'atode_at_x');
      expect(await vault.read('other'), isNull);
    });

    test('with ATODE_TOKEN it only reads', () {
      final store = VaultCredentialStore(
        EnvironmentVault({'ATODE_TOKEN': token}, vault),
        'p',
      );
      expect(store.canWrite, isFalse);
    });

    test('GH54-AC34: the lock is a private file that is not the lock of '
        'the links', () async {
      final store = VaultCredentialStore(vault, 'p', folder: folder);
      final order = <String>[];
      final first = store.locked(() async {
        order.add('first in');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        order.add('first out');
      });
      final second = store.locked(() async => order.add('second'));
      await Future.wait([first, second]);
      expect(order, ['first in', 'first out', 'second']);
      final file = File('${folder.path}/auth.lock');
      expect(file.existsSync(), isTrue);
      expect(file.statSync().mode & 0x1ff, 0x180);
      expect(File('${folder.path}/lock').existsSync(), isFalse);
    });
  });
}
