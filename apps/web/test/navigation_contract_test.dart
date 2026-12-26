/// GH-143: the web navigation has the destinations of the saved navigation
/// iteration. The test reads `design/iterations/navigation/surface.json`
/// offline and compares it with the rendered app. The app never reads it.
@TestOn('browser')
library;

import 'dart:convert';

import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/app_view.dart';
import 'package:atode_web/src/browser_navigation.dart';
import 'package:jaspr/client.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

import 'app_controller_test.dart' show FakeApi;

/// Runs on the VM, because a browser cannot read a file of the repository.
const _reader = '''
import 'dart:io';

void hybridMain(dynamic channel) {
  channel.sink.add(
    File('../../design/iterations/navigation/surface.json').readAsStringSync(),
  );
  channel.sink.close();
}
''';

typedef _Shown = ({String event, String label});
typedef _Component = Map<String, Object?>;

Map<String, _Component> _componentsOf(List<Object?> messages) => {
  for (final message in messages.cast<Map<String, Object?>>())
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

List<web.HTMLElement> _links() {
  final found = web.document.querySelectorAll('nav[aria-label="Main"] a');
  return [
    for (var i = 0; i < found.length; i++) found.item(i)! as web.HTMLElement,
  ];
}

List<_Shown> _rendered() => [
  for (final link in _links())
    (
      event: link.getAttribute('data-page') ?? '',
      label: (link.textContent ?? '').trim(),
    ),
];

List<String?> _current() => [
  for (final link in _links())
    if (link.getAttribute('aria-current') == 'page')
      link.getAttribute('data-page'),
];

String? _layout() =>
    web.document.querySelector('[data-layout]')?.getAttribute('data-layout');

Future<void> _until(String what, bool Function() ready) async {
  for (var i = 0; i < 200; i++) {
    if (ready()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('The page did not show $what.');
}

void main() {
  late String source;
  late BrowserNavigation navigation;
  List<Object?> surface() => jsonDecode(source) as List<Object?>;

  /// Show one of the three layouts: the frame of the test sets the width.
  Future<void> show(String layout) async {
    final frame = web.window.frameElement! as web.HTMLElement;
    frame.style.width = layout == 'drawer' ? '390px' : '1024px';
    if (layout != 'drawer') navigation.choose(layout);
    await _until('the narrow query', () {
      return navigation.narrow == (layout == 'drawer');
    });
    navigation.resized!();
    await _until(layout, () => _layout() == layout && _links().isNotEmpty);
  }

  setUpAll(() async {
    source = await spawnHybridCode(_reader).stream.single as String;
    web.document.body!.append(web.HTMLDivElement()..id = 'app');
    navigation = BrowserNavigation();
    final controller = AppController(
      FakeApi(),
      go: navigation.replace,
      push: navigation.push,
      returnSearch: navigation.returnSearch,
    );
    navigation.listen(controller);
    runApp(AppView(controller, navigation), attachTo: '#app');
    await _until('the signed-in app', () => _layout() != null);
  });

  for (final layout in ['tabs', 'sidebar', 'drawer']) {
    test('$layout: the destinations, the labels and the order match the '
        'saved iteration', () async {
      await show(layout);
      expect(_saved(surface()), isNotEmpty);
      expect(_rendered(), _saved(surface()));
    });

    test('$layout: a click on a saved destination selects only that '
        'destination', () async {
      await show(layout);
      for (final (:event, :label) in _saved(surface())) {
        final link = _links().singleWhere(
          (one) => (one.textContent ?? '').trim() == label,
          orElse: () => fail('The app has no destination "$label".'),
        );
        link.click();
        await _until('"$label" as current', () {
          return _current().contains(event);
        });
        expect(_current(), [event]);
      }
    });
  }

  group('a changed iteration does not match the app:', () {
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
      test(name, () async {
        await show('tabs');
        final changed = surface();
        change(_componentsOf(changed));
        expect(_rendered(), isNot(_saved(changed)));
      });
    }
  });
}
