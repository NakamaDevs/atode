@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

Map<String, Object?> readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

String pubspecVersion() => RegExp(
  r'^version:\s*(\S+)',
  multiLine: true,
).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;

void main() {
  group('manifest.json', () {
    late Map<String, Object?> manifest;

    setUp(() => manifest = readJson('web/manifest.json'));

    test('M3-AC11: is Manifest V3 with the pubspec version', () {
      expect(manifest['manifest_version'], 3);
      expect(manifest['version'], pubspecVersion());
      expect(manifest['name'], 'Atode');
    });

    test('M3-AC11: asks only for storage, alarms, contextMenus, and '
        'activeTab (alarms since #38)', () {
      expect((manifest['permissions']! as List).toSet(), {
        'storage',
        'alarms',
        'contextMenus',
        'activeTab',
      });
      expect(manifest['permissions'], hasLength(4));
      for (final key in [
        'host_permissions',
        'optional_permissions',
        'optional_host_permissions',
        'content_scripts',
        'externally_connectable',
        'web_accessible_resources',
      ]) {
        expect(manifest.containsKey(key), isFalse, reason: key);
      }
    });

    test('M5-AC8: has an options page in a tab', () {
      expect(manifest['options_ui'], {
        'page': 'options.html',
        'open_in_tab': true,
      });
      expect(File('web/options.html').existsSync(), isTrue);
    });

    test('M6-AC4, M11-AC19: has version 0.4.0 and an icon for every size', () {
      expect(pubspecVersion(), '0.4.0');
      final icons = {
        for (final size in [16, 32, 48, 128]) '$size': 'icons/atode-$size.png',
      };
      expect(manifest['icons'], icons);
      expect((manifest['action']! as Map)['default_icon'], icons);
      for (final path in icons.values) {
        expect(File('web/$path').existsSync(), isTrue, reason: path);
      }
    });

    test('M3-AC11: points at the compiled worker and the popup', () {
      expect(manifest['background'], {'service_worker': 'background.dart.js'});
      expect((manifest['action']! as Map)['default_popup'], 'index.html');
    });
  });
}
