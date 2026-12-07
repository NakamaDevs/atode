import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'src/accounts/accounts.dart';
import 'src/accounts/bootstrap.dart';
import 'src/auth/api_token.dart';
import 'src/generated/endpoints.dart';
import 'src/generated/protocol.dart';

/// Builds the Atode server from command line [args].
///
/// Throws [StateError] when the legacy `atodeApiToken` password is set but
/// unusable, or set without the owner of the M7 data (M8-AC17).
Serverpod buildServer(List<String> args) =>
    _build(args, Platform.environment).$1;

/// Builds and starts the Atode server, then moves the M7 data to the owner
/// (M8-AC16). [environment] defaults to the process environment.
Future<Serverpod> startServer(
  List<String> args, {
  Map<String, String>? environment,
}) async {
  final (pod, legacyToken, owner) = _build(
    args,
    environment ?? Platform.environment,
  );
  await pod.start();
  final session = await pod.createSession(enableLogging: false);
  try {
    await bootstrapOwner(session, legacyToken: legacyToken, owner: owner);
  } finally {
    await session.close();
  }
  return pod;
}

(Serverpod, String?, Owner?) _build(
  List<String> args,
  Map<String, String> environment,
) {
  final pod = Serverpod(
    args,
    Protocol(),
    Endpoints(),
    authenticationHandler: _authenticate,
  );
  final legacyToken = readLegacyToken(pod.getPassword, runMode: pod.runMode);
  final owner = readOwner(
    environment,
    legacyToken: legacyToken,
    runMode: pod.runMode,
  );
  return (pod, legacyToken, owner);
}

/// Finds the account and client of a bearer token (M8-AC4, AC5). The
/// account id is the user identifier, and the client id is the auth id.
Future<AuthenticationInfo?> _authenticate(Session session, String token) async {
  final owner = await Accounts(session).authenticateToken(token);
  if (owner == null) return null;
  return AuthenticationInfo(
    owner.accountId.uuid,
    const {},
    authId: owner.clientId.uuid,
  );
}

/// Starts the Atode server.
Future<void> run(List<String> args) async {
  await startServer(args);
}
