/// GH134-AC6: the popup has the destinations of the saved navigation
/// iteration. The test reads the file offline. The extension never does.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/popup_view.dart';
import 'package:jaspr/server.dart';
import 'package:test/test.dart';

import 'popup_controller_test.dart' show FakeBackend;

/// The iteration that the owner chose. #143 saves it.
final saved = File('../../design/iterations/navigation/surface.json');

/// A copy of `docs/research/gh-133/fixture.json` of the review branch. The
/// test uses it only while [saved] does not exist. Remove it after #143.
final copy = File('test/fixtures/navigation_surface.json');

typedef Destination = ({String event, String label});

/// The event of the iteration for each action of the popup.
const events = {
  'links': 'links',
  'sessions': 'sessions',
  'open-options': 'settings',
};

/// The destinations of the A2UI messages in [json], in the order of the row.
/// The file is the list of messages, or an object with it in `surface`.
List<Destination> destinationsOf(Object? json) {
  final messages = (json is Map ? json['surface'] : json)! as List;
  final components = {
    for (final message in messages.cast<Map<String, Object?>>())
      if (message['updateComponents'] case {
        'components': final List<Object?> all,
      })
        for (final one in all.cast<Map<String, Object?>>())
          one['id']! as String: one,
  };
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

/// The destinations in the popup [html], and the events that are current.
({List<Destination> all, List<String> current}) shownIn(String html) {
  final nav = RegExp('<nav.*?</nav>', dotAll: true).stringMatch(html)!;
  final buttons = [
    for (final match in RegExp(
      '<button([^>]*)>(.*?)</button>',
      dotAll: true,
    ).allMatches(nav))
      (
        // An action that the map does not have keeps its own name.
        event: switch (RegExp('data-action="([^"]+)"')
            .firstMatch(match[1]!)![1]!) {
          final action => events[action] ?? action,
        },
        label: match[2]!
            .replaceAll(RegExp('<svg.*?</svg>', dotAll: true), '')
            .replaceAll(RegExp('<[^>]+>'), '')
            .trim(),
        current: match[1]!.contains('aria-current="page"'),
      ),
  ];
  return (
    all: [for (final one in buttons) (event: one.event, label: one.label)],
    current: [
      for (final one in buttons)
        if (one.current) one.event,
    ],
  );
}

void main() {
  setUpAll(Jaspr.initializeApp);

  Object? iteration() =>
      jsonDecode((saved.existsSync() ? saved : copy).readAsStringSync());

  Future<({List<Destination> all, List<String> current})> popup(
    PopupPage page,
  ) async {
    final controller = PopupController(FakeBackend());
    await controller.start();
    controller.show(page);
    final response = await renderComponent(
      PopupView(
        controller,
        identity: const ExtensionIdentity(name: 'Atode', title: 'Atode'),
      ),
      standalone: true,
    );
    return shownIn(utf8.decode(response.body));
  }

  test('GH134-AC6: the popup has the destinations, the labels, and the order '
      'of the saved iteration', () async {
    final expected = destinationsOf(iteration());
    expect(expected, isNotEmpty);
    for (final page in PopupPage.values) {
      expect((await popup(page)).all, expected, reason: page.name);
    }
  });

  test('GH134-AC6: each view selects only its own destination of the saved '
      'iteration', () async {
    final names = [for (final one in destinationsOf(iteration())) one.event];
    // Settings opens the options page, so the popup never selects it.
    expect([for (final page in PopupPage.values) page.name, 'settings'], names);
    for (final page in PopupPage.values) {
      expect((await popup(page)).current, [page.name]);
    }
  });

  group('GH134-AC6: a changed iteration does not match the popup:', () {
    final changes = <String, void Function(List<Object?> components)>{
      'another label': (all) => _byId(all, 'linksLabel')['text'] = 'Library',
      'another order': (all) =>
          _byId(all, 'root')['children'] = ['sessions', 'links', 'settings'],
      'one destination less': (all) =>
          _byId(all, 'root')['children'] = ['links', 'sessions'],
      'another event': (all) => _byId(all, 'settings')['action'] = {
        'event': {'name': 'account'},
      },
    };
    for (final MapEntry(key: name, value: change) in changes.entries) {
      test(name, () async {
        final json = iteration();
        final messages = (json is Map ? json['surface'] : json)! as List;
        for (final message in messages.cast<Map<String, Object?>>()) {
          if (message['updateComponents'] case {
            'components': final List<Object?> all,
          }) {
            change(all);
          }
        }
        final changed = destinationsOf(json);
        expect((await popup(PopupPage.links)).all, isNot(changed));
      });
    }
  });

  test('GH134-AC6: the extension does not read the iteration at '
      'runtime', () {
    final sources = [
      File('pubspec.yaml'),
      for (final folder in ['lib', 'web'])
        for (final file in Directory(folder).listSync(recursive: true))
          if (file is File &&
              RegExp(r'\.(dart|html|css|json)$').hasMatch(file.path))
            file,
    ];
    expect(sources.length, greaterThan(20));
    final names = RegExp(
      'surface.json|navigation_surface|design/iterations|a2ui',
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

Map<String, Object?> _byId(List<Object?> components, String id) => components
    .cast<Map<String, Object?>>()
    .firstWhere((one) => one['id'] == id);
