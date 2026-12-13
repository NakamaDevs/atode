/// Runs the stub GitHub of the development stack (GH48-AC4).
///
/// `apphost/apphost.mts` starts it as the `github` resource and gives it a
/// free port in `PORT`. It runs until Aspire stops it.
library;

import 'dart:async';
import 'dart:io';

import 'package:atode_e2e/dev_github_stub.dart';

Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '');
  if (port == null) {
    stderr.writeln('PORT is not set. Start the stack with `mise run dev`.');
    exitCode = 64;
    return;
  }
  final github = await startDevGitHubStub(port: port);
  stdout.writeln(
    'Stub GitHub on ${github.url}. Every sign-in returns '
    '$devOwnerLogin ($devOwnerId).',
  );
  final stop = Completer<void>();
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) {
      if (!stop.isCompleted) stop.complete();
    });
  }
  await stop.future;
  await github.close();
  exit(0);
}
