/// The name of the password that holds the M7 single-user API token. Since
/// M8 it only seeds the owner's "Migrated client" at start.
const apiTokenPassword = 'atodeApiToken';

/// The shortest legacy token the server accepts.
const minApiTokenLength = 32;

/// The token in config/passwords.yaml for the test run mode. The repository
/// is public, so this token protects nothing.
const committedTestToken = 'atode-test-token-for-local-tests-only';

/// Returns the legacy API token from [getPassword], or null when it is not
/// set.
///
/// Throws [StateError] when it is shorter than [minApiTokenLength], or the
/// public [committedTestToken] in any [runMode] but test.
String? readLegacyToken(
  String? Function(String name) getPassword, {
  required String runMode,
}) {
  const where =
      'Set it in config/passwords.yaml or in the '
      'SERVERPOD_PASSWORD_$apiTokenPassword environment variable, or unset '
      'it.';
  final token = getPassword(apiTokenPassword);
  if (token == null || token.isEmpty) return null;
  if (token.length < minApiTokenLength) {
    throw StateError(
      'The $apiTokenPassword password must have at least '
      '$minApiTokenLength characters, not ${token.length}. $where',
    );
  }
  if (token == committedTestToken && runMode != 'test') {
    throw StateError(
      'The $apiTokenPassword password is the public test token from the '
      'repository. It works only in the test run mode, not in $runMode. '
      '$where',
    );
  }
  return token;
}
