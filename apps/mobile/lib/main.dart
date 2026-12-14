import 'package:material_ui/material_ui.dart';

import 'src/file_storage_area.dart';
import 'src/mobile_controller.dart';
import 'src/pigeon/share_api.g.dart';
import 'src/secure_storage_area.dart';
import 'src/share_inbox.dart';
import 'src/ui/atode_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
