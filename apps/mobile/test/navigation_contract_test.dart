/// GH136-AC2: the mobile app has the destinations of the saved navigation
/// iteration (#143). The test reads the file offline. The app never does.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shad/shad.dart';

import 'support.dart';

typedef _Shown = ({String event, String label});
typedef _Component = Map<String, Object?>;

/// The iteration that the owner chose (#143).
List<Object?> _surface() => jsonDecode(
  File('../../design/iterations/navigation/surface.json').readAsStringSync(),
) as List<Object?>;

Map<String, _Component> _componentsOf(List<Object?> messages) => {
  for (final message in messages.cast<_Component>())
    if (message['updateComponents'] case {
      'components': final List<Object?> all,
    })
      for (final one in all.cast<_Component>()) one['id']! as String: one,
};

/// The buttons of the root row, in their order.
List<_Shown> _saved(List<Object?> messages) {
  final components = _componentsOf(messages);
  return [
    for (final id in components['root']!['children']! as List)
      if (components[id]! case {
        'component': 'Button',
        'child': final String child,
        'action': {'event': {'name': final String event}},
      })
        (event: event, label: components[child]!['text']! as String)
      else
        throw FormatException('"$id" is not a button with an event.'),
  ];
}

final _buttons = find.descendant(
  of: find.byKey(const Key('destinations')),
  matching: find.byType(ShadButton),
);

String _eventOf(Widget button) =>
    (button.key! as ValueKey<String>).value.replaceFirst('open-', '');

/// The destinations as the reader sees them, sorted by their place.
List<_Shown> _rendered(WidgetTester tester, {required bool vertical}) {
  final all = _buttons.evaluate().toList();
  double place(Element one) {
    final at = tester.getTopLeft(find.byWidget(one.widget));
    return vertical ? at.dy : at.dx;
  }

  all.sort((a, b) => place(a).compareTo(place(b)));
  return [
    for (final one in all)
      (
        event: _eventOf(one.widget),
        label: tester
            .widget<Text>(
              find.descendant(
                of: find.byWidget(one.widget),
                matching: find.byType(Text),
              ),
            )
            .data!,
      ),
  ];
}

/// The selected destinations, from the semantics.
List<String> _selected(WidgetTester tester) => [
  for (final one in _buttons.evaluate())
    if (tester
            .getSemantics(find.byWidget(one.widget))
            .getSemanticsData()
            .flagsCollection
            .isSelected ==
        Tristate.isTrue)
      _eventOf(one.widget),
];

void main() {
  /// Shows one of the two layouts, with its destinations in view.
  Future<void> show(WidgetTester tester, String layout) async {
    await resize(tester, Size(layout == 'drawer' ? 390 : 1024, 844));
    answerPendingShare(tester, null);
    await pumpApp(
      tester,
      AtodeMobileApp(controller: controllerFor(memoryArea())),
    );
    if (layout == 'drawer') await tapKey(tester, 'open-menu');
    expect(find.byKey(Key('navigation-$layout')), findsOneWidget);
  }

  for (final layout in ['tabs', 'drawer']) {
    testWidgets('GH136-AC2 $layout: the destinations, the labels, the order, '
        'and the selected state match the saved iteration', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, layout);
      final saved = _saved(_surface());
      expect(saved, isNotEmpty);
      expect(_rendered(tester, vertical: layout != 'tabs'), saved);
      for (final (:event, :label) in saved) {
        await tester.tap(
          find.descendant(of: _buttons, matching: find.text(label)),
        );
        await tester.pumpAndSettle();
        if (layout == 'drawer') await tapKey(tester, 'open-menu');
        expect(_selected(tester), [event]);
      }
      semantics.dispose();
    });
  }

  group('GH136-AC2 a changed iteration does not match the app:', () {
    final changes = <String, void Function(Map<String, _Component> all)>{
      'another label': (all) => all['linksLabel']!['text'] = 'Library',
      'another order': (all) =>
          all['root']!['children'] = ['sessions', 'links', 'settings'],
      'one destination less': (all) =>
          all['root']!['children'] = ['links', 'sessions'],
      'another event': (all) => all['settings']!['action'] = {
        'event': {'name': 'account'},
      },
    };
    for (final MapEntry(key: name, value: change) in changes.entries) {
      testWidgets(name, (tester) async {
        await show(tester, 'tabs');
        final changed = _surface();
        change(_componentsOf(changed));
        expect(_rendered(tester, vertical: false), isNot(_saved(changed)));
      });
    }
  });

  test('GH136-AC2 the app does not read the iteration at runtime', () {
    final sources = [
      File('pubspec.yaml'),
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart')) file,
    ];
    expect(sources.length, greaterThan(10));
    final names = RegExp(
      'surface.json|design/iterations|a2ui',
      caseSensitive: false,
    );
    for (final file in sources) {
      expect(
        names.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });
}
