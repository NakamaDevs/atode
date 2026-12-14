import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _url = 'http://localhost:8080';
const _token = 'synthetic-token-0123456789-abcdefghijklmnop';

Link _link(String path, {bool archived = false}) {
  final link = Link.capture(
    url: 'https://example.com/$path',
    title: 'Synthetic $path',
    savedAt: DateTime.utc(2026, 12, 1),
    source: LinkSource.manual,
  );
  return archived ? link.archive(DateTime.utc(2026, 12, 2)) : link;
}

void main() {
  late FakeStorageArea files;
  late FakeStorageArea secrets;
  late FakeServer server;

  final live = [_link('live-1'), _link('live-2')];
  final archived = [
    for (var i = 1; i <= 3; i++) _link('archived-$i', archived: true),
  ];

  // The fake area waits for a timer, which a widget test does not run
  // outside a pump: so the test writes its map.
  setUp(() {
    files = memoryArea();
    secrets = memoryArea();
    server = FakeServer();
    files.values[StorageAreaLinkStore.storageKey] = jsonEncode({
      for (final link in [...live, ...archived])
        link.normalizedUrl: link.toJson(),
    });
    secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
      'serverUrl': '$_url/',
      'token': _token,
    });
  });

  Future<void> start(WidgetTester tester) async {
    answerPendingShare(tester, null);
    await pumpApp(
      tester,
      AtodeMobileApp(
        controller: controllerFor(files, secrets: secrets, server: server),
      ),
    );
    await settleSync(tester);
  }

  Future<void> openArchive(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('open-archive')));
    await tester.pumpAndSettle();
  }

  bool deletedOnServer(Link link) =>
      server.states[link.normalizedUrl]?.isDeleted ?? false;

  testWidgets('GH69-AC11 the list shows live links, the archive screen the '
      'archived links', (tester) async {
    await start(tester);
    expect(find.byKey(const ValueKey('link-row')), findsNWidgets(2));
    expect(find.text('Synthetic live-1'), findsOneWidget);
    expect(find.text('Synthetic archived-1'), findsNothing);

    await openArchive(tester);
    expect(find.byKey(const ValueKey('archived-row')), findsNWidgets(3));
    expect(find.text('Synthetic archived-1'), findsOneWidget);
    expect(find.text('Synthetic live-1'), findsNothing);
  });

  testWidgets('GH69-AC12 delete one archived link after the confirmation', (
    tester,
  ) async {
    await start(tester);
    await openArchive(tester);

    await tester.tap(find.byKey(const ValueKey('delete')).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 archived link?'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cancel-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('archived-row')), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('delete')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('archived-row')), findsNWidgets(2));

    await settleSync(tester);
    expect(archived.where(deletedOnServer), hasLength(1));
    expect(live.where(deletedOnServer), isEmpty);
  });

  testWidgets('GH69-AC12 select all and delete the archived links', (
    tester,
  ) async {
    await start(tester);
    await openArchive(tester);
    expect(find.text('Delete selected (0)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('check')).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (1)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('select-all')));
    await tester.pumpAndSettle();
    expect(find.text('Delete selected (3)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('delete-selected')));
    await tester.pumpAndSettle();
    expect(find.text('Delete 3 archived links?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.text('No archived links.'), findsOneWidget);

    await settleSync(tester);
    expect(archived.every(deletedOnServer), isTrue);
    expect(live.where(deletedOnServer), isEmpty);
    // The main list still has the live links.
    await tester.tap(find.byKey(const ValueKey('archive-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-row')), findsNWidgets(2));
  });
}
