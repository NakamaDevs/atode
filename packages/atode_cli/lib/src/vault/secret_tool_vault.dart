import 'dart:convert';
import 'dart:io';

import 'token_vault.dart';

/// What a command wrote, and its exit code.
final class CommandResult {
  const CommandResult(this.exitCode, this.stdout, this.stderr);

  final int exitCode;
  final String stdout;
  final String stderr;
}

/// Runs a command with [input] on its standard input. Tests pass a fake.
typedef RunCommand = Future<CommandResult> Function(
  String executable,
  List<String> arguments, {
  String? input,
});

/// Runs [executable] with no shell, and sends [input] on standard input.
Future<CommandResult> runCommand(
  String executable,
  List<String> arguments, {
  String? input,
}) async {
  final process = await Process.start(executable, arguments);
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  if (input != null) process.stdin.write(input);
  try {
    await process.stdin.close();
  } on Object {
    // The command ended before it read its input. Its exit code says why.
  }
  return CommandResult(await process.exitCode, await out, await err);
}

/// Keeps tokens in the Secret Service (GNOME Keyring, KWallet) through
/// `secret-tool` from `libsecret-tools` (GH34-AC6).
///
/// The token goes to `secret-tool store` on standard input, so it is never
/// in the arguments of a process, which `ps` shows.
final class SecretToolVault implements TokenVault {
  SecretToolVault({this.run = runCommand, this.service = vaultService});

  /// Runs `secret-tool`. Tests pass a fake.
  final RunCommand run;
  final String service;

  static const _tool = 'secret-tool';

  @override
  String get description => 'the Secret Service';

  List<String> _attributes(String profile) => [
    'service',
    service,
    'account',
    profile,
  ];

  @override
  Future<String?> read(String profile) async {
    final CommandResult result;
    try {
      result = await run(_tool, ['lookup', ..._attributes(profile)]);
    } on ProcessException {
      return null;
    }
    if (result.exitCode != 0 && result.stderr.trim().isNotEmpty) {
      // No entry is exit 1 with no text. Exit 1 with text is a keyring
      // that is locked or not there, and "not signed in" would be wrong.
      // The text of secret-tool is left out: only the code is safe.
      throw VaultException(
        'Cannot read the token: the Secret Service did not answer '
        '(secret-tool exit code ${result.exitCode}). Start a keyring, such '
        'as GNOME Keyring, or set ATODE_TOKEN to the token instead.',
      );
    }
    if (result.exitCode != 0 || result.stdout.isEmpty) return null;
    return result.stdout;
  }

  @override
  Future<void> write(String profile, String token) async {
    final CommandResult result;
    try {
      result = await run(_tool, [
        'store',
        '--label=Atode CLI ($profile)',
        ..._attributes(profile),
      ], input: token);
    } on ProcessException {
      throw const VaultException(
        'Cannot store the token: secret-tool is not installed. Install '
        'libsecret-tools (Debian, Ubuntu) or libsecret (Fedora, Arch), or '
        'set ATODE_TOKEN to the token instead.',
      );
    }
    if (result.exitCode != 0) {
      // The error text of secret-tool is left out: only the code is safe.
      throw VaultException(
        'Cannot store the token: the Secret Service did not answer '
        '(secret-tool exit code ${result.exitCode}). Start a keyring, such '
        'as GNOME Keyring, or set ATODE_TOKEN to the token instead.',
      );
    }
  }

  @override
  Future<bool> delete(String profile) async {
    if (await read(profile) == null) return false;
    final result = await run(_tool, ['clear', ..._attributes(profile)]);
    if (result.exitCode != 0) {
      throw VaultException(
        'Cannot delete the token: secret-tool exit code ${result.exitCode}.',
      );
    }
    return true;
  }
}
