import 'package:material_ui/material_ui.dart';

import 'src/file_storage_area.dart';
import 'src/mobile_controller.dart';
import 'src/pigeon/share_api.g.dart';
import 'src/ui/atode_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final folder = await AppHost().dataFolder();
  final controller = MobileController.open(FileStorageArea('$folder/atode'));
  runApp(AtodeMobileApp(controller: controller));
}
