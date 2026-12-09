/// Checks the token vault of this system with a synthetic token
/// (GH34-AC6): store, read, replace, read, delete, read. It uses its own
/// service name, so it never touches a real Atode entry.
///
/// `scripts/cli-secret-service-check.sh` compiles it for Linux and runs it
/// in a container with GNOME Keyring. With `--expect-no-store` it checks
/// that a system with no Secret Service gives the error of GH34-AC7.
library;

import 'dart:io';

import 'package:atode_cli/atode_cli.dart';

Future<void> main(List<String> arguments) async {
  final vault = switch (Platform.operatingSystem) {
    'macos' => MacKeychainVault(service: 'dev.nakamadevs.atode.probe'),
    _ => SecretToolVault(service: 'dev.nakamadevs.atode.probe'),
  };
  const profile = 'probe';
  void check(bool passed, String what) {
    stdout.writeln('${passed ? 'ok  ' : 'FAIL'} $what');
    if (!passed) exitCode = 1;
  }

  if (arguments.contains('--expect-no-store')) {
    try {
      await vault.write(profile, 'synthetic-token-1');
      check(false, 'write fails with no Secret Service');
    } on VaultException catch (error) {
      check(
        error.message.contains('ATODE_TOKEN') &&
            !error.message.contains('synthetic-token'),
        'write fails with a message that names ATODE_TOKEN',
      );
    }
    try {
      await vault.read(profile);
      check(false, 'read fails with no Secret Service');
    } on VaultException catch (error) {
      check(
        error.message.contains('ATODE_TOKEN'),
        'read fails with a message that names ATODE_TOKEN',
      );
    }
    return;
  }
  stdout.writeln('vault: ${vault.description}');
  check(await vault.read(profile) == null, 'no token before the store');
  await vault.write(profile, 'synthetic-token-1');
  check(await vault.read(profile) == 'synthetic-token-1', 'read after store');
  await vault.write(profile, 'synthetic-token-2');
  check(await vault.read(profile) == 'synthetic-token-2', 'read after replace');
  check(await vault.read('other') == null, 'another profile has no token');
  check(await vault.delete(profile), 'delete says that there was a token');
  check(await vault.read(profile) == null, 'no token after the delete');
  check(!await vault.delete(profile), 'a second delete finds nothing');
}
