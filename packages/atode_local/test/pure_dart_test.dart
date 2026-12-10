@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

/// The imports that would tie the package to one platform (GH17-AC1).
const forbidden = [
  'dart:io',
  'dart:html',
  'dart:js_interop',
  'dart:js_interop_unsafe',
  'package:web/',
  'package:flutter/',
];

final _import = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');

void main() {
  test('GH17-AC1: lib/ imports no platform library', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    final names = files.map((file) => file.uri.pathSegments.last).toSet();
    expect(
      names,
      containsAll([
        'storage_area.dart',
        'serial_lock.dart',
        'storage_area_link_store.dart',
        'link_saver.dart',
        'link_syncer.dart',
        'sync_settings.dart',
      ]),
    );
    final found = <String>[];
    for (final file in files) {
      for (final line in file.readAsLinesSync()) {
        final uri = _import.firstMatch(line)?.group(1);
        if (uri != null && forbidden.any(uri.startsWith)) {
          found.add('${file.path}: $uri');
        }
      }
    }
    expect(found, isEmpty);
  });
}
