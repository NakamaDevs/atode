// Measures the main list with a large library in a profile build (GH-108).
//
//     flutter run --profile -d macos -t integration_test/list_profile.dart
//
// It writes synthetic links into a temporary folder, opens the app on them,
// scrolls, and prints one line for each step that starts with "profile:".
// It reads no saved link and no token, and it has no server.
import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/desktop_controller.dart';
import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

const _count = int.fromEnvironment('LINKS', defaultValue: 150000);

Link _link(int i) {
  final at = DateTime.utc(2015).add(Duration(minutes: 20 * i));
  final link = Link.capture(
    url: 'https://site${i % 900}.example/articles/$i',
    title: 'Synthetic link $i with a title of a usual length',
    savedAt: at,
    source: LinkSource.manual,
  );
  return i % 10 < 3 ? link.archive(at) : link;
}

/// Holds no token, so this program never reads the Keychain.
class _NoVault implements TokenVault {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('This program has no vault.');
}

void _print(String line) => debugPrint('profile: $line');

int get _rss => ProcessInfo.currentRss >> 20;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useBundledFonts();
  final folder = Directory.systemTemp.createTempSync('atode-profile-');
  try {
    await _run(folder.path);
  } on Object catch (error) {
    _print('failed: $error');
  } finally {
    folder.deleteSync(recursive: true);
    _print('done');
  }
}

Future<void> _run(String folder) async {
  _print('$_count links, rss at the start $_rss MiB');
  Future<DesktopController> open() async {
    final controller = await openDesktop(
      environment: {'ATODE_HOME': folder, 'HOME': folder},
      executable: Platform.resolvedExecutable,
      operatingSystem: Platform.operatingSystem,
      vault: _NoVault(),
      binary: '/usr/bin/false',
    );
    // The list shows to a person who signed in. The sync does not start.
    return controller..signedIn = true;
  }

  final controller = await open();
  final store = controller.service.links.store;
  for (var start = 0; start < _count; start += 5000) {
    await store.writeAll(
      put: [for (var i = start; i < start + 5000 && i < _count; i++) _link(i)],
    );
  }
  for (final start in ['first, makes the index', 'second']) {
    final watch = Stopwatch()..start();
    await (await open()).refresh();
    _print('load ($start): ${watch.elapsedMilliseconds} ms, rss $_rss MiB');
  }
  final timings = <FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(timings.addAll);
  runApp(AtodeDesktopApp(controller: controller, openUrl: (_) {}));
  await controller.refresh();
  while (controller.window.length == 0) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  await Future<void>.delayed(const Duration(seconds: 2));

  Future<void> step(String label, Future<void> Function() body) async {
    timings.clear();
    await body();
    // The engine sends the timings of a profile build each second.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    String times(Duration Function(FrameTiming) part) {
      final all = [for (final t in timings) part(t).inMicroseconds / 1000]
        ..sort();
      String at(double p) => all[(all.length * p).floor()].toStringAsFixed(1);
      return 'median ${at(0.5)}, p95 ${at(0.95)}, p99 ${at(0.99)}, '
          'max ${all.last.toStringAsFixed(1)} ms';
    }

    final slow = timings.where((t) => t.buildDuration.inMicroseconds > 16667);
    _print(
      '$label: ${timings.length} frames; build ${times((t) => t.buildDuration)}; '
      'raster ${times((t) => t.rasterDuration)}; '
      'builds over 16.7 ms: ${slow.length}; '
      'links in memory ${controller.links.length}, rss $_rss MiB',
    );
  }

  ScrollPosition position() {
    ScrollPosition? found;
    void visit(Element element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        final position = (element.state as ScrollableState).position;
        if (position.hasContentDimensions &&
            position.maxScrollExtent > 100000) {
          found ??= position;
        }
      }
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement!.visitChildren(visit);
    return found!;
  }

  await step('scroll, 3,000 pixels a second', () async {
    await position().animateTo(
      30000,
      duration: const Duration(seconds: 10),
      curve: Curves.linear,
    );
  });
  await step('fast scroll, 20,000 pixels a second', () async {
    await position().animateTo(
      230000,
      duration: const Duration(seconds: 10),
      curve: Curves.linear,
    );
  });
  await step('20 jumps to far places', () async {
    for (var i = 1; i <= 20; i++) {
      final at = position();
      at.jumpTo(at.maxScrollExtent * ((i * 7) % 20) / 20);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  });
  await step('a page of 500 new links in the middle of the list', () async {
    await store.writeAll(
      put: [for (var i = _count; i < _count + 500; i++) _link(i)],
    );
    await controller.refresh();
  });
}
