import 'dart:convert';

import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late List<Uri> opened;

  Future<void> openSync(WidgetTester tester, {String? server}) async {
    opened = [];
    final secrets = memoryArea();
    // A synthetic connection: no real server, no real token.
    if (server != null) {
      secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
        'serverUrl': server,
        'token': 'synthetic-token-0123456789-abcdefghijklmnop',
      });
    }
    final controller = controllerFor(
      memoryArea(),
      secrets: secrets,
      check: (_) async => ServerCheck.connected,
    );
    answerPendingShare(tester, null);
    await pumpApp(
      tester,
      AtodeMobileApp(
        controller: controller,
        openLink: (url) async {
          opened.add(url);
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
  }

  const button = ValueKey('delete-account');

  testWidgets('a connected phone opens the deletion page of its server', (
    tester,
  ) async {
    await openSync(tester, server: 'https://atode.example.test/');
    await tester.ensureVisible(find.byKey(button));
    await tester.tap(find.byKey(button));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://atode.example.test/delete-account')]);
  });

  testWidgets('a self-hosted server with a port gets its own page', (
    tester,
  ) async {
    await openSync(tester, server: 'http://192.0.2.10:8190');
    await tester.ensureVisible(find.byKey(button));
    await tester.tap(find.byKey(button));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('http://192.0.2.10:8190/delete-account')]);
  });

  testWidgets('with sync off there is no account to delete', (tester) async {
    await openSync(tester);
    expect(find.byKey(button), findsNothing);
  });
}
