@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

/// The classes that #17 moved to `packages/atode_local` (GH17-AC8).
const moved = [
  'StorageArea',
  'SerialLock',
  'ChromeStorageLinkStore',
  'StorageAreaLinkStore',
  'LinkSyncer',
  'SyncState',
  'SyncStateStore',
  'PendingChange',
  'LinkSaver',
  'SaveOutcome',
  'SyncSettings',
  'SyncSettingsStore',
  'StorageAreaSyncSettings',
];

final _declaration = RegExp(
  r'^\s*(?:(?:abstract|final|base|interface|sealed|mixin)\s+)*'
  r'(?:class|enum|mixin|typedef)\s+(\w+)',
);

void main() {
  test('GH17-AC8: the extension declares none of the moved classes', () {
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final line in file.readAsLinesSync()) {
        final name = _declaration.firstMatch(line)?.group(1);
        if (name != null && moved.contains(name)) {
          found.add('${file.path}: $name');
        }
      }
    }
    expect(found, isEmpty);
  });
}
