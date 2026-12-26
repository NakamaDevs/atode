import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/link_opener.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// A launcher in memory: it records each URL and answers with [answer], or
/// throws [failure] when it is set.
final class FakeLauncher {
  FakeLauncher({this.answer = true, this.failure});

  final bool answer;
  final Object? failure;
  final opened = <Uri>[];

  Future<bool> call(Uri url) async {
    opened.add(url);
    if (failure case final error?) throw error;
    return answer;
  }
}

Link _link(String path) => Link.capture(
  url: 'https://example.com/$path',
  title: 'Synthetic $path',
  savedAt: DateTime.utc(2026, 12, 1),
  source: LinkSource.manual,
);

void main() {
  group('openableUrl (GH-85)', () {
    test('accepts http and https URLs with a host', () {
      expect(
        openableUrl('https://example.com/a?b=1#c'),
        Uri.parse('https://example.com/a?b=1#c'),
      );
      expect(
        openableUrl('http://example.com'),
        Uri.parse('http://example.com'),
      );
      expect(openableUrl(' HTTPS://Example.com/x '), isNotNull);
    });

    test('refuses URLs that are not valid or not http or https', () {
      for (final text in [
        '',
        'not a url',
        'example.com/no-scheme',
        'https://',
        'http:///path-only',
        'ftp://example.com/file',
        'javascript:alert(1)',
        'mailto:someone@example.com',
        'file:///etc/hosts',
        'tel:+15555550100',
        'https://exa mple.com',
      ]) {
        expect(openableUrl(text), isNull, reason: text);
      }
    });
  });

  group('openSavedLink (GH-85)', () {
    test('opens a valid URL through the launcher', () async {
      final launcher = FakeLauncher();
      expect(
        await openSavedLink('https://example.com/a', launcher.call),
        OpenLinkResult.opened,
      );
      expect(launcher.opened, [Uri.parse('https://example.com/a')]);
    });

    test('never calls the launcher for a URL it cannot open', () async {
      final launcher = FakeLauncher();
      expect(
        await openSavedLink('ftp://example.com/a', launcher.call),
        OpenLinkResult.notSupported,
      );
      expect(launcher.opened, isEmpty);
    });

    test('reports a failure when the system says no', () async {
      expect(
        await openSavedLink(
          'https://example.com/a',
          FakeLauncher(answer: false).call,
        ),
        OpenLinkResult.failed,
      );
    });

    test('reports a failure when the launcher throws', () async {
      expect(
        await openSavedLink(
          'https://example.com/a',
          FakeLauncher(failure: PlatformException(code: 'channel-error')).call,
        ),
        OpenLinkResult.failed,
      );
    });
  });

  group('the saved-link row (GH-85)', () {
    late FakeStorageArea files;
    final links = [_link('first'), _link('second')];

    setUp(() {
      files = memoryArea();
      files.values[StorageAreaLinkStore.storageKey] = jsonEncode({
        for (final link in links) link.normalizedUrl: link.toJson(),
      });
    });

    Future<void> start(WidgetTester tester, FakeLauncher launcher) async {
      answerPendingShare(tester, null);
      await pumpApp(
        tester,
        AtodeMobileApp(
          controller: controllerFor(files),
          openLink: launcher.call,
        ),
      );
      await settleSync(tester);
    }

    Finder row(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byKey(const ValueKey('link-row')),
    );

    testWidgets('a tap on the title opens the URL of that row', (tester) async {
      final launcher = FakeLauncher();
      await start(tester, launcher);
      await tester.tap(find.text('Synthetic second'));
      await tester.pumpAndSettle();
      expect(launcher.opened, [Uri.parse('https://example.com/second')]);
      expect(find.byKey(const ValueKey('open-link-error')), findsNothing);
    });

    testWidgets('a tap on the host line opens the URL', (tester) async {
      final launcher = FakeLauncher();
      await start(tester, launcher);
      await tester.tapAt(tester.getCenter(find.text('example.com').first));
      await tester.pumpAndSettle();
      expect(launcher.opened, hasLength(1));
    });

    testWidgets('a tap on the empty part of the row opens the URL', (
      tester,
    ) async {
      final launcher = FakeLauncher();
      await start(tester, launcher);
      // The right end of the row has no text.
      final box = tester.getRect(row('Synthetic first'));
      await tester.tapAt(Offset(box.right - 8, box.center.dy));
      await tester.pumpAndSettle();
      expect(launcher.opened, [Uri.parse('https://example.com/first')]);
    });

    testWidgets('the row is a link with a tap action for a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final launcher = FakeLauncher();
      await start(tester, launcher);
      final node = tester.getSemantics(row('Synthetic first'));
      expect(node.flagsCollection.isLink, isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      tester.semantics.tap(find.semantics.byLabel(RegExp('Synthetic first')));
      await tester.pumpAndSettle();
      expect(launcher.opened, [Uri.parse('https://example.com/first')]);
      semantics.dispose();
    });

    testWidgets('a long press does not open the URL', (tester) async {
      final launcher = FakeLauncher();
      await start(tester, launcher);
      await tester.longPress(find.text('Synthetic first'));
      await tester.pumpAndSettle();
      expect(launcher.opened, isEmpty);
    });

    testWidgets('a scroll or a pull to sync does not open the URL', (
      tester,
    ) async {
      final launcher = FakeLauncher();
      await start(tester, launcher);
      await tester.drag(find.text('Synthetic first'), const Offset(0, 120));
      await settleSync(tester);
      expect(launcher.opened, isEmpty);
    });

    testWidgets('a launch failure shows a message', (tester) async {
      final launcher = FakeLauncher(answer: false);
      await start(tester, launcher);
      await tester.tap(find.text('Synthetic first'));
      await tester.pump();
      expect(launcher.opened, hasLength(1));
      expect(find.byKey(const ValueKey('open-link-error')), findsOneWidget);
      expect(find.text('Could not open the link'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('a launcher error shows a message', (tester) async {
      final launcher = FakeLauncher(
        failure: PlatformException(code: 'channel-error'),
      );
      await start(tester, launcher);
      await tester.tap(find.text('Synthetic first'));
      await tester.pump();
      expect(find.text('Could not open the link'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('the archive screen still opens and its rows do not open '
        'links', (tester) async {
      final launcher = FakeLauncher();
      await start(tester, launcher);
      await tester.tap(find.byKey(const ValueKey('open-archive')));
      await tester.pumpAndSettle();
      expect(find.text('No archived links.'), findsOneWidget);
      expect(launcher.opened, isEmpty);
    });
  });
}
