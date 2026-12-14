import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';

import 'src/file_storage_area.dart';
import 'src/mobile_controller.dart';
import 'src/pigeon/share_api.g.dart';
import 'src/secure_storage_area.dart';
import 'src/share_inbox.dart';
import 'src/ui/atode_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Inter comes from the app, never from the network (GH60-AC13).
  useBundledFonts();
  final host = AppHost();
  final folder = await host.dataFolder();
  final inbox = await host.inboxFolder();
  final controller = MobileController.open(
    FileStorageArea('$folder/atode'),
    secrets: SecureStorageArea(),
  );
  runApp(
    AtodeMobileApp(
      controller: controller,
      inbox: inbox == null ? null : ShareInbox(inbox),
    ),
  );
}
