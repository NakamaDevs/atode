/// The Atode options page, compiled with dart2js to options.dart.js.
library;

import 'package:atode_chrome_extension/src/chrome_options_backend.dart';
import 'package:atode_chrome_extension/src/options_controller.dart';
import 'package:atode_chrome_extension/src/options_view.dart';
import 'package:jaspr/client.dart';

void main() {
  runApp(
    OptionsView(OptionsController(ChromeOptionsBackend())),
    attachTo: '#app',
  );
}
