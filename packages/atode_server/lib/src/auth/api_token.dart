import 'dart:convert';

import 'package:serverpod/serverpod.dart';

/// The name of the password that holds the single-user API token.
const apiTokenPassword = 'atodeApiToken';

/// The shortest API token the server accepts.
const minApiTokenLength = 32;

/// The token in config/passwords.yaml for the test run mode. The repository
/// is public, so this token protects nothing.
const committedTestToken = 'atode-test-token-for-local-tests-only';

/// Returns the API token from [getPassword], or throws [StateError] when it
/// is missing, shorter than [minApiTokenLength], or the public
/// [committedTestToken] in any [runMode] but test.
String requireApiToken(
  String? Function(String name) getPassword, {
  required String runMode,
}) {
  const where =
      'Set it in config/passwords.yaml or in the '
      'SERVERPOD_PASSWORD_$apiTokenPassword environment variable.';
  final token = getPassword(apiTokenPassword);
  if (token == null || token.isEmpty) {
    throw StateError('The server needs the $apiTokenPassword password. $where');
  }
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

/// An authentication handler that accepts only [expected].
///
/// The comparison takes the same time for every token of a given length,
/// so response times do not tell how much of a guess is right.
AuthenticationHandler apiTokenHandler(String expected) {
  final expectedBytes = utf8.encode(expected);
  return (session, token) async {
    if (!_constantTimeEquals(utf8.encode(token), expectedBytes)) return null;
    return AuthenticationInfo('owner', const {}, authId: 'api-token');
  };
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  var difference = a.length ^ b.length;
  for (var i = 0; i < b.length; i++) {
    difference |= (i < a.length ? a[i] : 0) ^ b[i];
  }
  return difference == 0;
}
