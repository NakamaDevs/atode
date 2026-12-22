@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

Map<String, Object?> readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

String pubspecVersion() => RegExp(
  r'^version:\s*(\S+)',
  multiLine: true,
).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;

/// The ID that the manifest key gives. The server lists it in
/// `ATODE_EXTENSION_IDS` (GH53-AC19).
const extensionId = 'hcmmleoimidfhekojfiemiehkocohfod';

void main() {
  group('manifest.json', () {
    late Map<String, Object?> manifest;

    setUp(() => manifest = readJson('web/manifest.json'));

    test('M3-AC11: is Manifest V3 with the pubspec version', () {
      expect(manifest['manifest_version'], 3);
      expect(manifest['version'], pubspecVersion());
      expect(manifest['name'], 'Atode');
    });

    test('M3-AC11, GH77-AC44, GH109-AC11: asks only for storage, alarms, '
        'contextMenus, tabs, and identity (alarms since #38, identity since '
        '#53, tabs in place of activeTab since #109), and not for '
        'unlimitedStorage', () {
      expect((manifest['permissions']! as List).toSet(), {
        'storage',
        'alarms',
        'contextMenus',
        'tabs',
        'identity',
      });
      expect(manifest['permissions'], hasLength(5));
      // The sign-in window needs no OAuth client of Google.
      expect(manifest.containsKey('oauth2'), isFalse);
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

    test('GH109-AC18: has the shortcut of Pocket for one tab and the one of '
        'OneTab for all tabs', () {
      final commands = (manifest['commands']! as Map)
          .cast<String, Map<String, Object?>>();
      expect(
        {
          for (final command in commands.entries)
            command.key: command.value['suggested_key'],
        },
        {
          'save-tab': {'default': 'Ctrl+Shift+P', 'mac': 'Command+Shift+P'},
          'save-all-tabs': {'default': 'Alt+Shift+1'},
          'open-atode': null,
        },
      );
      // The worker runs each command, and Chrome needs its description.
      expect(commands.keys, ToolbarActions.menu.keys);
      for (final command in commands.values) {
        expect(command['description'], isNotEmpty);
      }
      expect(
        commands.values.where((c) => c.containsKey('suggested_key')).length,
        lessThanOrEqualTo(4),
      );
    });

    test('GH53-AC34: the key gives the extension one ID on every '
        'computer', () {
      final der = base64.decode(manifest['key']! as String);
      final digest = sha256.convert(der).bytes.take(16);
      final id = [
        for (final byte in digest) ...[byte >> 4, byte & 15],
      ].map((nibble) => String.fromCharCode(97 + nibble)).join();
      expect(id, extensionId);
      expect(id, matches(r'^[a-p]{32}$'));
    });

    test('M5-AC8: has an options page in a tab', () {
      expect(manifest['options_ui'], {
        'page': 'options.html',
        'open_in_tab': true,
      });
      expect(File('web/options.html').existsSync(), isTrue);
    });

    test('M6-AC4, GH-17: has the version and an icon for every size', () {
      expect(pubspecVersion(), '0.15.0');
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
      // GH-101: a click opens the popup and saves nothing.
      expect((manifest['action']! as Map)['default_title'], 'Atode');
    });
  });
}
