import 'dart:io';

import 'package:atode_local/atode_local.dart' show LinkView;

import 'desktop_controller.dart';
import 'mcp_control.dart';

/// Whether the app runs its self-check (GH30-AC16): the argument
/// `--self-check`, or `ATODE_DESKTOP_SELF_CHECK=1`.
bool wantsSelfCheck(List<String> arguments, Map<String, String> environment) =>
    arguments.contains('--self-check') ||
    environment['ATODE_DESKTOP_SELF_CHECK'] == '1';

/// Reads the profile and runs the bundled `atode --version`. Returns the
/// exit code: 0 when both work. Writes one line for each step to [log].
Future<int> selfCheck(
  DesktopController controller,
  void Function(String line) log,
) async {
  try {
    await controller.load();
    // The controller holds only the links near the screen (GH-108).
    var count = 0;
    for (final view in [LinkView.live, LinkView.archived]) {
      count += (await controller.service.links.store.snapshot(view)).length;
    }
    log(
      'self-check: profile read, $count links, '
      'signed in: ${controller.signedIn}',
    );
    final mcp = controller.mcp;
    if (mcp is BundledMcp) {
      final result = await Process.run(mcp.binary, ['--version']);
      log('self-check: ${mcp.binary} --version: ${'${result.stdout}'.trim()}');
      if (result.exitCode != 0) {
        log('self-check: FAILED, exit code ${result.exitCode}');
        return 1;
      }
    }
    log('self-check: OK');
    return 0;
  } on Object catch (error) {
    log('self-check: FAILED (${error.runtimeType})');
    return 1;
  }
}
