import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_mobile/src/ui/settings_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  Future<String> urlField(WidgetTester tester, AtodeMobileApp app) async {
    answerPendingShare(tester, null);
    await pumpApp(tester, app);
    await goTo(tester, 'settings');
    return tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(const ValueKey('server-url')),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;
  }

  testWidgets('GH87: the sync screen starts with the production server by '
      'default', (tester) async {
    final url = await urlField(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    expect(url, SettingsView.productionServerUrl);
    expect(url, 'https://atode.nakamadevs.com/');
  });

  testWidgets('GH87: a gallery can give a synthetic default server', (
    tester,
  ) async {
    final url = await urlField(
      tester,
      AtodeMobileApp(
        controller: controllerFor(memoryArea()),
        defaultServerUrl: 'https://atode.example.com/',
      ),
    );
    expect(url, 'https://atode.example.com/');
  });
}
