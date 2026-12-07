import 'package:serverpod/serverpod.dart';

import 'src/generated/endpoints.dart';
import 'src/generated/protocol.dart';

/// Builds the Atode server from command line [args].
Serverpod buildServer(List<String> args) =>
    Serverpod(args, Protocol(), Endpoints());

/// Starts the Atode server.
Future<void> run(List<String> args) async {
  await buildServer(args).start();
}
