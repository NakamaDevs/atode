import 'dart:io';

import 'package:atode_cli/src/vault/secret_tool_vault.dart';
import 'package:atode_cli/src/vault/token_vault.dart';
import 'package:test/test.dart';

const token = 'atode_synthetic-test-token-0123456789abcdef';

/// A fake `secret-tool` that records each call.
final class FakeSecretTool {
  final calls = <({List<String> arguments, String? input})>[];
  final secrets = <String, String>{};
  int? failWith;
  bool missing = false;

  Future<CommandResult> run(
    String executable,
    List<String> arguments, {
    String? input,
  }) async {
    if (missing) {
      throw const ProcessException('secret-tool', [], 'No such file', 2);
    }
    expect(executable, 'secret-tool');
    calls.add((arguments: arguments, input: input));
    if (failWith != null) {
      return CommandResult(failWith!, '', 'Cannot autolaunch D-Bus');
    }
    final account = arguments.last;
    switch (arguments.first) {
      case 'store':
        secrets[account] = input!;
        return const CommandResult(0, '', '');
      case 'lookup':
        final secret = secrets[account];
        return secret == null
            ? const CommandResult(1, '', '')
            : CommandResult(0, secret, '');
      case 'clear':
        secrets.remove(account);
        return const CommandResult(0, '', '');
    }
    fail('unexpected secret-tool call: $arguments');
  }
}

void main() {
  group('GH34-AC6: the Secret Service vault', () {
    late FakeSecretTool tool;
    late SecretToolVault vault;

    setUp(() {
      tool = FakeSecretTool();
      vault = SecretToolVault(run: tool.run);
    });

    test('a keyring that does not answer is an error for read and delete, '
        'not "no token"', () async {
      await vault.write('default', token);
      tool.failWith = 1;
      for (final call in [
        () => vault.read('default'),
        () => vault.delete('default'),
      ]) {
        await expectLater(
          call,
          throwsA(
            isA<VaultException>()
                .having((e) => e.message, 'message', contains('ATODE_TOKEN'))
                .having((e) => e.message, 'message', isNot(contains('D-Bus'))),
          ),
        );
      }
    });

    test('sends the token on standard input, never as an argument', () async {
      await vault.write('default', token);
      final call = tool.calls.single;
      expect(call.arguments, [
        'store',
        '--label=Atode CLI (default)',
        'service',
        'dev.nakamadevs.atode',
        'account',
        'default',
      ]);
      expect(call.input, token);
      expect(call.arguments.join(' '), isNot(contains(token)));
    });

    test('reads the token that it stored, for the same profile only', () async {
      await vault.write('default', token);
      expect(await vault.read('default'), token);
      expect(await vault.read('alfred'), isNull);
      expect(tool.calls.last.arguments, [
        'lookup',
        'service',
        'dev.nakamadevs.atode',
        'account',
        'alfred',
      ]);
    });

    test('deletes the entry and says if there was one', () async {
      await vault.write('default', token);
      expect(await vault.delete('default'), isTrue);
      expect(await vault.read('default'), isNull);
      expect(await vault.delete('default'), isFalse);
    });

    test('GH34-AC7: with no secret-tool, the error names ATODE_TOKEN and '
        'libsecret-tools', () async {
      tool.missing = true;
      await expectLater(
        vault.write('default', token),
        throwsA(
          isA<VaultException>()
              .having((e) => e.message, 'message', contains('ATODE_TOKEN'))
              .having((e) => e.message, 'message', contains('libsecret-tools'))
              .having((e) => '$e', 'text', isNot(contains(token))),
        ),
      );
      // A read with no Secret Service finds no token; it does not fail.
      expect(await vault.read('default'), isNull);
    });

    test('GH34-AC7: with no Secret Service, the error names ATODE_TOKEN '
        'and never the token', () async {
      tool.failWith = 1;
      await expectLater(
        vault.write('default', token),
        throwsA(
          isA<VaultException>()
              .having((e) => e.message, 'message', contains('ATODE_TOKEN'))
              .having((e) => '$e', 'text', isNot(contains(token))),
        ),
      );
    });
  });

  group('GH34-AC7: ATODE_TOKEN', () {
    test('wins over the stored token on a read', () async {
      final inner = MemoryVault();
      await inner.write('default', 'stored-token');
      final vault = EnvironmentVault({'ATODE_TOKEN': token}, inner);
      expect(await vault.read('default'), token);
      expect(vault.fromEnvironment, isTrue);
    });

    test('that is not set or empty reads the stored token', () async {
      final inner = MemoryVault();
      await inner.write('default', 'stored-token');
      for (final environment in [
        <String, String>{},
        {'ATODE_TOKEN': '  '},
      ]) {
        final vault = EnvironmentVault(environment, inner);
        expect(await vault.read('default'), 'stored-token');
        expect(vault.fromEnvironment, isFalse);
      }
    });

    test('never changes: write and delete go to the stored token', () async {
      final inner = MemoryVault();
      final vault = EnvironmentVault({'ATODE_TOKEN': token}, inner);
      await vault.write('default', 'new-token');
      expect(await inner.read('default'), 'new-token');
      expect(await vault.delete('default'), isTrue);
      expect(await inner.read('default'), isNull);
    });
  });

  test('GH34-AC6: the vault for an operating system', () {
    expect(platformVault('linux'), isA<SecretToolVault>());
    expect(platformVault('macos').description, 'the macOS Keychain');
    expect(() => platformVault('windows'), throwsA(isA<VaultException>()));
  });
}
