@Tags(['keychain'])
@TestOn('mac-os')
library;

import 'dart:math';

import 'package:atode_cli/src/vault/mac_keychain_vault.dart';
import 'package:test/test.dart';

/// Runs against the real login Keychain, with its own service name and a
/// synthetic token, and deletes its entry at the end:
///
///     dart test --run-skipped --tags keychain
void main() {
  final vault = MacKeychainVault(service: 'dev.nakamadevs.atode.test');
  final profile = 'test-${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  tearDown(() => vault.delete(profile));

  test('GH34-AC6: the Keychain vault stores, replaces, reads, and deletes '
      'a token', () async {
    expect(await vault.read(profile), isNull);
    await vault.write(profile, 'synthetic-token-1');
    expect(await vault.read(profile), 'synthetic-token-1');
    await vault.write(profile, 'synthetic-token-2 ñ');
    expect(await vault.read(profile), 'synthetic-token-2 ñ');
    expect(await vault.delete(profile), isTrue);
    expect(await vault.read(profile), isNull);
    expect(await vault.delete(profile), isFalse);
  });
}
