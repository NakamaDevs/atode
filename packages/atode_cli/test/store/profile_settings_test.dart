import 'package:atode_cli/src/store/profile.dart';
import 'package:test/test.dart';

import '../sync/fake_storage_area.dart';

void main() {
  group('GH30-AC14a: the MCP switch in the profile settings', () {
    late FakeStorageArea area;
    late ProfileSettings settings;

    setUp(() {
      area = FakeStorageArea();
      settings = ProfileSettings(area);
    });

    test('a missing field means on', () async {
      expect(await settings.mcpEnabled(), isTrue);
      await settings.setServerUrl('https://atode.example/');
      expect(await settings.mcpEnabled(), isTrue);
    });

    test('off is stored as mcp_enabled: false', () async {
      await settings.setMcpEnabled(false);
      expect(await settings.mcpEnabled(), isFalse);
      expect(await area.get(ProfileSettings.key), {'mcp_enabled': false});
      await settings.setMcpEnabled(true);
      expect(await settings.mcpEnabled(), isTrue);
    });

    test('a sign-in that writes the server URL keeps the switch', () async {
      await settings.setMcpEnabled(false);
      await settings.setServerUrl('https://atode.example/');
      expect(await settings.mcpEnabled(), isFalse);
      expect(await settings.serverUrl(), 'https://atode.example/');
    });

    test('a change of the switch keeps the server URL', () async {
      await settings.setServerUrl('https://atode.example/');
      await settings.setMcpEnabled(false);
      expect(await settings.serverUrl(), 'https://atode.example/');
      expect(await area.get(ProfileSettings.key), {
        'serverUrl': 'https://atode.example/',
        'mcp_enabled': false,
      });
    });

    test('a value that is not a bool means on', () async {
      await area.set(ProfileSettings.key, {'mcp_enabled': 'no'});
      expect(await settings.mcpEnabled(), isTrue);
    });
  });
}
