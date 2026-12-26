/// GH-135: the navigation in a real macOS window that shrinks and grows.
///
///     flutter test integration_test/navigation_window_test.dart -d macos
///
/// It uses synthetic links in memory. It has no server, and it reads no
/// profile and no Keychain. With `--dart-define=ATODE_NAV_SHOTS=/folder` it
/// writes a PNG file for each size, light and dark.
library;

import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/navigation.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support.dart';

const _shots = String.fromEnvironment('ATODE_NAV_SHOTS');

typedef _Id = Pointer<Void>;

/// Calls the Objective-C runtime, so the test needs no plugin and no
/// permission to move the window.
final class _Window {
  static final _lib = DynamicLibrary.process();
  static final _malloc = _lib
      .lookupFunction<
        Pointer<Uint8> Function(UintPtr),
        Pointer<Uint8> Function(int)
      >('malloc');
  static final _free = _lib
      .lookupFunction<Void Function(_Id), void Function(_Id)>('free');
  static final _class = _lib
      .lookupFunction<
        _Id Function(Pointer<Uint8>),
        _Id Function(Pointer<Uint8>)
      >('objc_getClass');
  static final _selector = _lib
      .lookupFunction<
        _Id Function(Pointer<Uint8>),
        _Id Function(Pointer<Uint8>)
      >('sel_registerName');
  static final _send = _lib
      .lookupFunction<_Id Function(_Id, _Id), _Id Function(_Id, _Id)>(
        'objc_msgSend',
      );
  static final _sendSize = _lib
      .lookupFunction<
        Void Function(_Id, _Id, Double, Double),
        void Function(_Id, _Id, double, double)
      >('objc_msgSend');

  static _Id _named(_Id Function(Pointer<Uint8>) find, String name) {
    final text = _malloc(name.length + 1);
    text.asTypedList(name.length + 1)
      ..setAll(0, name.codeUnits)
      ..[name.length] = 0;
    final found = find(text);
    _free(text.cast());
    return found;
  }

  static _Id _call(_Id target, String name) =>
      _send(target, _named(_selector, name));

  /// Gives the content of the first window this size.
  static void resize(double width, double height) {
    final app = _call(_named(_class, 'NSApplication'), 'sharedApplication');
    final window = _call(_call(app, 'windows'), 'firstObject');
    _sendSize(window, _named(_selector, 'setContentSize:'), width, height);
  }
}

final _frame = GlobalKey();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final brightness in Brightness.values) {
    testWidgets('GH133-AC12 GH135-AC3 the real window shrinks and grows, '
        '${brightness.name}', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      useBundledFonts();
      final app = TestApp();
      await app.signInBefore();
      const sites = ['typecase', 'tideline', 'gridline', 'waypoint', 'folio'];
      for (var i = 0; i < 60; i++) {
        app.server.put(
          LinkState.created(
            Link.capture(
              url: 'https://${sites[i % 5]}.example/field-note-$i',
              title: 'Field note $i about ${sites[i % 5]}',
              savedAt: DateTime.utc(2026, 11, 1).add(Duration(hours: 9 * i)),
              source: LinkSource.chromeExtension,
            ).copyWith(
              tags: [
                if (i % 3 == 0) 'session:Field notes',
                if (i % 5 == 0) 'session:Studio references',
              ],
            ),
          ),
        );
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: _frame,
          child: AtodeDesktopApp(controller: app.controller, openUrl: (_) {}),
        ),
      );
      await app.controller.load();
      await app.controller.syncNow();
      await tester.pumpAndSettle();

      Future<void> tap(String key) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
      }

      Future<void> resize(double width) async {
        _Window.resize(width, 760);
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          final view = tester.view;
          if (view.physicalSize.width / view.devicePixelRatio == width) break;
        }
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(_frame)).width, width);
        expect(tester.takeException(), isNull);
      }

      Future<void> shot(String name) async {
        if (_shots.isEmpty) return;
        final boundary =
            _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$_shots/$name-${brightness.name}.png')
            .writeAsBytes(png!.buffer.asUint8List());
      }

      double place() => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const Key('links')),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;

      await resize(1200);
      await tester.enterText(find.byKey(const Key('search')), 'field');
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const Key('links')), const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.pump(AnchoredList.settleTime);
      await tester.tap(find.byKey(const ValueKey('link-tile')).at(3));
      await tester.pumpAndSettle();
      final selected = app.controller.selected;
      final before = place();
      expect(before, greaterThan(500));

      for (final layout in WideLayout.values) {
        await tap('open-settings');
        await tap('layout-${layout.name}');
        await shot('window-settings-${layout.name}');
        await tap('open-sessions');
        await shot('window-sessions-${layout.name}');
        await tap('open-links');
        for (final width in [1440.0, 1005.0, 1004.0, 800.0, 799.0, 640.0]) {
          await resize(width);
          final shown = NavigationLayout.of(width, layout);
          expect(find.byKey(Key('navigation-${shown.name}')), findsOneWidget);
          expect(place(), before, reason: '$width');
          expect(app.controller.selected, selected);
          final panes = (
            tester.getSize(find.byKey(const Key('links'))).width.round(),
            tester.getSize(find.byType(LinkDetails)).width.round(),
          );
          print(
            'window ${width.round()} ${layout.name}: ${shown.name}, '
            'list ${panes.$1}, details ${panes.$2}',
          );
          await shot('window-${width.round()}-${layout.name}');
        }
        await tap('open-menu');
        await shot('window-menu-${layout.name}');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await resize(1200);
      }
      expect(app.controller.query, 'field');
      await tester.tap(find.byKey(const ValueKey('link-tile')).at(3));
      await tester.pumpAndSettle();
      final now = app.controller.selected;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pumpAndSettle();
      expect(app.controller.selected, isNot(now));
    }, skip: !Platform.isMacOS);
  }
}
