import 'package:serverpod/serverpod.dart';

import 'src/auth/api_token.dart';
import 'src/generated/endpoints.dart';
import 'src/generated/protocol.dart';

/// Builds the Atode server from command line [args].
///
/// Throws [StateError] when the `atodeApiToken` password is missing or too
/// short, so the server never runs without a usable token.
Serverpod buildServer(List<String> args) {
  late final AuthenticationHandler handler;
  final pod = Serverpod(
    args,
    Protocol(),
    Endpoints(),
    authenticationHandler: (session, token) => handler(session, token),
  );
  handler = apiTokenHandler(
    requireApiToken(pod.getPassword, runMode: pod.runMode),
  );
  return pod;
}

/// Starts the Atode server.
Future<void> run(List<String> args) async {
  await buildServer(args).start();
}
