import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/share_inbox.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('the list is empty before the first share', (tester) async {
    answerPendingShare(tester, null);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    await tester.pumpAndSettle();
    expect(find.text('No saved links yet.'), findsOneWidget);
  });

  testWidgets('V2-AC9 a cold-start share is taken once and saved once', (
    tester,
  ) async {
    final calls = answerPendingShare(
      tester,
      SharedItem(text: 'https://example.com/cold', subject: 'Synthetic cold'),
    );
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    await tester.pumpAndSettle();
    expect(calls(), 1);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Synthetic cold'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);

    // A rebuild does not ask again.
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    await tester.pumpAndSettle();
    expect(calls(), 1);
    await settleSync(tester);
  });

  testWidgets('V2-AC10 a warm share through ShareReceiver is saved once', (
    tester,
  ) async {
    answerPendingShare(tester, null);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    await tester.pumpAndSettle();
    await sendShare(
      tester,
      SharedItem(text: 'Synthetic warm https://example.com/warm'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Synthetic warm'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);

    await sendShare(tester, SharedItem(text: 'https://example.com/warm'));
    await tester.pumpAndSettle();
    expect(find.text('Already saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    await settleSync(tester);
  });

  testWidgets('V2-AC7 a share with no link shows "No link to save"', (
    tester,
  ) async {
    answerPendingShare(tester, SharedItem(text: 'no link'));
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    await tester.pumpAndSettle();
    expect(find.text('No link to save'), findsOneWidget);
    expect(find.text('No saved links yet.'), findsOneWidget);
  });

  testWidgets('a row shows the host under the title', (tester) async {
    answerPendingShare(tester, SharedItem(text: 'https://example.org/p/q'));
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    await tester.pumpAndSettle();
    expect(find.text('https://example.org/p/q'), findsOneWidget);
    expect(find.text('example.org'), findsOneWidget);
    await settleSync(tester);
  });

  testWidgets('GH19-AC3 the inbox is read on start', (tester) async {
    answerPendingShare(tester, null);
    final inbox = _MemoryInbox([
      SharedItem(url: 'https://example.com/ios', subject: 'Synthetic iOS'),
    ]);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea()), inbox: inbox),
    );
    await tester.pumpAndSettle();
    expect(inbox.drains, 1);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Synthetic iOS'), findsOneWidget);
    await settleSync(tester);
  });

  testWidgets('GH19-AC5 the inbox is read again on resume', (tester) async {
    answerPendingShare(tester, null);
    final inbox = _MemoryInbox([]);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea()), inbox: inbox),
    );
    await tester.pumpAndSettle();
    expect(find.text('No saved links yet.'), findsOneWidget);

    inbox.items.add(SharedItem(url: 'https://example.com/resume'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(inbox.drains, 2);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    await settleSync(tester);
  });

  // Saves a share, then makes the activity again [later] with its state.
  Future<void> makeAgain(WidgetTester tester, Duration later) async {
    final start = DateTime.utc(2026, 12, 13, 9);
    answerPendingShare(tester, null);
    final area = memoryArea();
    // The saved state of the activity when Dart deletes the inbox file.
    late TestRestorationData saved;
    final inbox = _MemoryInbox([
      SharedItem(text: 'https://example.com/cold', subject: 'Synthetic cold'),
    ], onDelete: () async => saved = await tester.getRestorationData());
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(area), inbox: inbox),
    );
    expect(find.text('Saved'), findsOneWidget);
    await settleSync(tester);

    // Android makes the activity again: a new engine with that state.
    await tester.pumpWidget(const SizedBox());
    await tester.restoreFrom(saved);
    await pumpApp(
      tester,
      AtodeMobileApp(
        key: UniqueKey(),
        controller: controllerFor(area, clock: () => start.add(later)),
        inbox: inbox,
      ),
    );
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    await settleSync(tester);
  }

  testWidgets('GH169-AC3 the next activity still shows "Saved"', (
    tester,
  ) async {
    await makeAgain(tester, const Duration(seconds: 5));
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('GH169-AC3 a start hours later shows no old message', (
    tester,
  ) async {
    await makeAgain(tester, const Duration(hours: 2));
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('GH169-AC4 a signal reads the inbox with no resume', (
    tester,
  ) async {
    answerPendingShare(tester, null);
    final inbox = _MemoryInbox([]);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea()), inbox: inbox),
    );
    // In split screen, the app gets the share but not the focus.
    inbox.items.add(SharedItem(text: 'https://example.com/split'));
    await sendShare(tester, SharedItem());
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    await settleSync(tester);
  });

  testWidgets('GH169-AC2 a new start without saved state shows no message', (
    tester,
  ) async {
    answerPendingShare(tester, null);
    final area = memoryArea();
    await pumpApp(
      tester,
      AtodeMobileApp(
        controller: controllerFor(area),
        inbox: _MemoryInbox([SharedItem(text: 'https://example.com/a')]),
      ),
    );
    expect(find.text('Saved'), findsOneWidget);
    await settleSync(tester);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, AtodeMobileApp(controller: controllerFor(area)));
    expect(find.text('Saved'), findsNothing);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    await settleSync(tester);
  });

  testWidgets('GH169-AC6 iOS keeps no message in the restoration data', (
    tester,
  ) async {
    answerPendingShare(tester, null);
    final inbox = _MemoryInbox([SharedItem(url: 'https://example.com/ios')]);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea()), inbox: inbox),
    );
    expect(find.text('Saved'), findsOneWidget);
    expect(tester.binding.restorationManager.debugRootBucketAccessed, isFalse);
    await settleSync(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

/// An inbox in memory: each drain hands over the items once.
final class _MemoryInbox implements ShareInboxReader {
  _MemoryInbox(this.items, {this.onDelete});

  final List<SharedItem> items;

  /// Called when the app handled an item, where the real inbox deletes its
  /// file.
  final Future<void> Function()? onDelete;
  int drains = 0;

  @override
  Future<void> drain(Future<bool> Function(SharedItem item) receive) async {
    drains++;
    final now = [...items];
    items.clear();
    for (final item in now) {
      if (await receive(item)) await onDelete?.call();
    }
  }
}
