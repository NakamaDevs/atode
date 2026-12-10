import 'dart:io';

import 'package:atode_cli/atode_cli.dart';

/// The `atode` command. All of it is in the library, so other apps can run
/// the same commands.
Future<void> main(List<String> arguments) async {
  final code = await runAtode(
    arguments,
    io: systemIo(),
    services: openProfileService,
  );
  // `atode mcp serve` closes standard output when the client goes away.
  // A flush of a closed stream never ends, and a sync that still runs
  // would then keep the process alive, so the flush has a time limit.
  try {
    await Future.wait([stdout.flush(), stderr.flush()])
        .timeout(const Duration(seconds: 2));
  } on Object {
    // Nothing more can be written.
  }
  exit(code);
}
