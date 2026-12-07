import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'src/accounts/accounts.dart';
import 'src/accounts/bootstrap.dart';
import 'src/auth/api_token.dart';
import 'src/auth/github_sign_in.dart';
import 'src/generated/endpoints.dart';
import 'src/generated/protocol.dart';

export 'src/auth/github_sign_in.dart' show GitHubSignInConfig;

/// Builds the Atode server from command line [args].
///
/// Throws [StateError] when the legacy `atodeApiToken` password is set but
/// unusable, or set without the owner of the M7 data (M8-AC18).
Serverpod buildServer(List<String> args) =>
    _build(args, Platform.environment).$1;

/// Builds and starts the Atode server, then moves the M7 data to the owner
/// (M8-AC17). [environment] defaults to the process environment.
///
/// GitHub sign-in reads its settings from the passwords and [environment]
/// (M8-AC12). Tests pass [signInConfig] to use a stub GitHub.
Future<Serverpod> startServer(
  List<String> args, {
  Map<String, String>? environment,
  GitHubSignInConfig Function(Uri publicOrigin)? signInConfig,
}) async {
  final env = environment ?? Platform.environment;
  final (pod, legacyToken, owner) = _build(args, env);
  // Read the settings now, so a bad one stops the server at start.
  readSignInConfig(
    pod.getPassword,
    env,
    runMode: pod.runMode,
    publicOrigin: Uri.parse('http://localhost'),
  );
  pod.server.addMiddleware(
    gitHubSignIn(pod, () {
      final origin = publicOrigin(pod);
      return signInConfig?.call(origin) ??
          readSignInConfig(
            pod.getPassword,
            env,
            runMode: pod.runMode,
            publicOrigin: origin,
          );
    }),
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

/// The public origin of the API server, such as `https://atode-hdd.exe.xyz`.
/// A public port of 0 (tests) means the port the server listens on.
Uri publicOrigin(Serverpod pod) {
  final api = pod.config.apiServer;
  final port = api.publicPort == 0 ? pod.server.port : api.publicPort;
  final standard =
      (api.publicScheme == 'https' && port == 443) ||
      (api.publicScheme == 'http' && port == 80);
  return Uri(
    scheme: api.publicScheme,
    host: api.publicHost,
    port: standard ? null : port,
  );
}

/// Starts the Atode server.
Future<void> run(List<String> args) async {
  await startServer(args);
}
