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
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
