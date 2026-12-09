import 'mac_keychain_vault.dart';
import 'secret_tool_vault.dart';

/// Keeps the token of each profile in the secret store of the operating
/// system (GH34-AC6). An implementation never writes a token to a file, a
/// process argument, a log line, or an error message.
///
/// The desktop app gives its own implementation and reuses the rest.
abstract interface class TokenVault {
  /// A short name for messages, such as "the macOS Keychain".
  String get description;

  /// The token of [profile], or null when there is none.
  Future<String?> read(String profile);

  /// Stores [token] for [profile], in place of any earlier token.
  ///
  /// Throws [VaultException] when the secret store is not there.
  Future<void> write(String profile, String token);

  /// Deletes the token of [profile]. Returns whether there was one.
  Future<bool> delete(String profile);
}

/// The secret store refused a call. [message] is for the person, and never
/// holds a token.
final class VaultException implements Exception {
  const VaultException(this.message);

  final String message;

  @override
  String toString() => 'VaultException: $message';
}

/// The service name of every Atode entry in a secret store.
const vaultService = 'dev.nakamadevs.atode';

/// The vault of [operatingSystem] (`Platform.operatingSystem`): the login
/// Keychain on macOS, and the Secret Service on Linux.
TokenVault platformVault(String operatingSystem) => switch (operatingSystem) {
  'macos' => MacKeychainVault(),
  'linux' => SecretToolVault(),
  _ => throw VaultException(
    'Atode has no token store for $operatingSystem yet. '
    'Set ATODE_TOKEN to the token instead.',
  ),
};

/// Reads the token from the `ATODE_TOKEN` environment variable when it is
/// set, and from [inner] otherwise (GH34-AC7). Writes and deletes go to
/// [inner].
///
/// An environment variable is weaker than a secret store: other processes
/// of the same user can read it. It is for a system with no secret store.
final class EnvironmentVault implements TokenVault {
  EnvironmentVault(Map<String, String> environment, this.inner)
    : _token = _clean(environment[variable]);

  static const variable = 'ATODE_TOKEN';

  final TokenVault inner;
  final String? _token;

  static String? _clean(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Whether [read] answers from the environment.
  bool get fromEnvironment => _token != null;

  @override
  String get description => fromEnvironment
      ? 'the $variable environment variable'
      : inner.description;

  @override
  Future<String?> read(String profile) async =>
      _token ?? await inner.read(profile);

  @override
  Future<void> write(String profile, String token) =>
      inner.write(profile, token);

  @override
  Future<bool> delete(String profile) => inner.delete(profile);
}

/// A vault in memory, for tests and for a caller that brings its own token.
final class MemoryVault implements TokenVault {
  final _tokens = <String, String>{};

  @override
  String get description => 'memory';

  @override
  Future<String?> read(String profile) async => _tokens[profile];

  @override
  Future<void> write(String profile, String token) async =>
      _tokens[profile] = token;

  @override
  Future<bool> delete(String profile) async => _tokens.remove(profile) != null;
}
