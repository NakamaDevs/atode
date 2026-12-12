import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'src/desktop_wiring.dart';
import 'src/self_check.dart';
import 'src/ui/atode_app.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = await openDesktop(
    environment: Platform.environment,
    executable: Platform.resolvedExecutable,
    operatingSystem: Platform.operatingSystem,
  );
  runApp(
    AtodeDesktopApp(
      controller: controller,
      openUrl: (url) => unawaited(openInBrowser(url)),
    ),
  );
  if (wantsSelfCheck(arguments, Platform.environment)) {
    // GH30-AC16: the window is up. Check the profile and the bundled
    // binary, and end.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      exit(await selfCheck(controller, stdout.writeln));
    });
    return;
  }
  await controller.load();
}
