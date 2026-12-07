/// The Atode popup, compiled with dart2js to popup.dart.js.
library;

import 'package:atode_chrome_extension/src/chrome_popup_backend.dart';
import 'package:atode_chrome_extension/src/popup_controller.dart';
import 'package:atode_chrome_extension/src/popup_view.dart';
import 'package:jaspr/client.dart';

void main() {
  runApp(PopupView(PopupController(ChromePopupBackend())), attachTo: '#app');
}
