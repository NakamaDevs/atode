import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:atode_desktop/src/mcp_control.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

void main() {
  late Directory home;

  setUp(() async {
    home = await Directory.systemTemp.createTemp('atode-desktop-profile-');
  });

  tearDown(() => home.delete(recursive: true));

  Map<String, String> environment() => {
    'HOME': home.path,
    'ATODE_HOME': p.join(home.path, 'atode'),
    // The app never takes its token from the environment.
    'ATODE_TOKEN': 'atode_test_fake-token-0123456789abcdefghij',
  };

  test('GH30-AC7 the app keeps its links in the files of the desktop '
      'profile, the store that GH34-AC9 checks with the LinkStore '
      'contract', () async {
    final controller = await openDesktop(
      environment: environment(),
      executable: '/Applications/Atode.app/Contents/MacOS/Atode',
      operatingSystem: 'macos',
      vault: TestVault(),
    );
    final service = controller.service;
    expect(service.profile, 'desktop');
    expect(service.folder!.path, p.join(home.path, 'atode', 'desktop'));
    expect(service.store, isA<StorageAreaLinkStore>());
    expect(service.tokenFromEnvironment, isFalse);
    expect(
      await service.vault.read('desktop'),
      isNull,
      reason: 'ATODE_TOKEN is not the sign-in of the app',
    );

    await service.save('https://example.com/kept-in-files');
    final again = await openDesktop(
      environment: environment(),
      executable: '/Applications/Atode.app/Contents/MacOS/Atode',
      operatingSystem: 'macos',
      vault: TestVault(),
    );
    final links = await again.service.list();
    expect(links.single.url, 'https://example.com/kept-in-files');
    final folder = Directory(p.join(home.path, 'atode', 'desktop'));
    expect(folder.statSync().mode & 0x1ff, 0x1c0, reason: 'mode 0700');
    for (final file in folder.listSync().whereType<File>()) {
      expect(file.statSync().mode & 0x1ff, 0x180, reason: '${file.path} 0600');
    }
  }, skip: Platform.isMacOS || Platform.isLinux ? false : 'POSIX modes');

  test('GH30-AC12 the bundled binary is in the app bundle', () {
    expect(
      bundledBinaryPath(
        '/Applications/Atode.app/Contents/MacOS/Atode',
        'macos',
      ),
      '/Applications/Atode.app/Contents/Resources/bin/atode',
    );
    expect(
      bundledBinaryPath('/opt/atode-desktop/atode-desktop', 'linux'),
      '/opt/atode-desktop/bin/atode',
    );
  });

  test('GH30-AC13 the set-up line names the bundled binary and the mcp '
      'profile', () async {
    expect(
      mcpSetupLine(
        '/Applications/Atode.app/Contents/Resources/bin/atode',
        'mcp',
      ),
      'claude mcp add atode -- "/Applications/Atode.app/Contents/Resources/bin/atode" mcp serve',
    );
    expect(
      mcpSetupLine('/opt/atode-desktop/bin/atode', 'e2e-mcp'),
      'claude mcp add atode -- "/opt/atode-desktop/bin/atode" mcp serve --profile e2e-mcp',
    );
    final controller = await openDesktop(
      environment: environment(),
      executable: '/opt/atode-desktop/atode-desktop',
      operatingSystem: 'linux',
      vault: TestVault(),
    );
    expect(
      controller.mcp.setupLine,
      'claude mcp add atode -- "/opt/atode-desktop/bin/atode" mcp serve',
    );
  });

  test('GH30-AC14 the switch of the app is the mcp_enabled field that atode '
      'mcp serve reads', () async {
    final controller = await openDesktop(
      environment: environment(),
      executable: '/opt/atode-desktop/atode-desktop',
      operatingSystem: 'linux',
      vault: TestVault(),
    );
    expect(await controller.mcp.enabled(), isTrue);
    await controller.mcp.setEnabled(false);
    final mcpArea = FileStorageArea(
      Directory(p.join(home.path, 'atode', 'mcp')),
    );
    expect(await ProfileSettings(mcpArea).mcpEnabled(), isFalse);
    await ProfileSettings(mcpArea).setServerUrl('https://atode.example/');
    expect(
      await controller.mcp.enabled(),
      isFalse,
      reason: 'a sign-in of the binary keeps the switch (GH30-AC14a)',
    );
  });

  test('GH30-AC4 the device label names the system', () {
    expect(desktopLabel('macos'), 'Desktop on macOS');
    expect(desktopLabel('linux'), 'Desktop on Linux');
  });
}
