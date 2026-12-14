// GH19-AC7: the Pigeon calls reach the real Swift host on the simulator.
// Run by `mise run mobile:e2e:ios`:
//   flutter test integration_test/ios_inbox_test.dart -d <simulator>
import 'dart:convert';
import 'dart:io';

import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/file_storage_area.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/share_inbox.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'GH19-AC7 the iOS host gives the App Group inbox and no pending share',
    (tester) async {
      final host = AppHost();
      final inbox = await host.inboxFolder();
      final data = await host.dataFolder();
      expect(inbox, isNotNull, reason: 'the App Group container is missing');
      expect(inbox, contains('/Shared/AppGroup/'));
      expect(inbox, endsWith('/inbox'));
      expect(data, isNot(contains('/AppGroup/')));
      expect(await ShareHost().takePendingShare(), isNull);

      Directory(inbox!).createSync(recursive: true);
      final file = File('$inbox/1E2F3A4B-0000-4000-8000-000000000019.json')
        ..writeAsStringSync(
          jsonEncode({
            'v': 1,
            'url': 'https://example.com/integration-19',
            'text': null,
            'subject': 'Synthetic integration share',
            'at': DateTime.now().toUtc().toIso8601String(),
          }),
        );
      final store = Directory.systemTemp.createTempSync('atode-it-');
      addTearDown(() => store.deleteSync(recursive: true));
      final controller = MobileController.open(
        FileStorageArea(store.path),
        secrets: FakeStorageArea(),
      );

      // As main does: Inter comes from the app, never from the network.
      useBundledFonts();
      await tester.pumpWidget(
        AtodeMobileApp(controller: controller, inbox: ShareInbox(inbox)),
      );
      for (var i = 0; i < 50 && file.existsSync(); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(file.existsSync(), isFalse);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Synthetic integration share'), findsOneWidget);
    },
    skip: !Platform.isIOS,
  );
}
