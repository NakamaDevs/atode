import 'dart:io';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show HandoffClients;

import 'backup.dart';
import 'desktop_controller.dart';
import 'mcp_control.dart';
import 'version.dart';

/// The profile of the app, and of the MCP server. The E2E check names
/// others, so it never touches the profiles of the person.
const appProfileVariable = 'ATODE_DESKTOP_PROFILE';
const mcpProfileVariable = 'ATODE_DESKTOP_MCP_PROFILE';

/// The name of this device in the device list (GH30-AC4).
String desktopLabel(String operatingSystem) => switch (operatingSystem) {
  'macos' => 'Desktop on macOS',
  'linux' => 'Desktop on Linux',
  _ => 'Desktop on $operatingSystem',
};

/// The environment of the app and of the bundled binary, without
/// `ATODE_TOKEN`: the app always keeps its sign-in in the vault.
Map<String, String> desktopEnvironment(Map<String, String> environment) => {
  for (final entry in environment.entries)
    if (entry.key != EnvironmentVault.variable) entry.key: entry.value,
};

/// Runs [executable] with [arguments], as [Process.run] does.
typedef CommandRunner = Future<void> Function(
  String executable,
  List<String> arguments,
);

Future<void> _runCommand(String executable, List<String> arguments) =>
    Process.run(executable, arguments);

/// Opens [url] in the browser of the person (GH30-AC20). Only an absolute
/// http or https URL with a host goes to the opener of the system: it
/// reads a text that starts with "-" as an option, and opens a file path
/// or another scheme with its own handler.
Future<void> openInBrowser(
  String url, {
  CommandRunner run = _runCommand,
}) async {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !(uri.isScheme('http') || uri.isScheme('https')) ||
      uri.host.isEmpty) {
    return;
  }
  await run(Platform.isMacOS ? 'open' : 'xdg-open', [url]);
}

/// Opens links in the browser one after the other, so the tabs of a session
/// keep their order (GH126-AC2).
final class BrowserQueue {
  BrowserQueue({this._open = openInBrowser});

  final Future<void> Function(String url) _open;
  Future<void> _last = Future.value();

  /// Ends when every link so far is open.
  Future<void> get idle => _last;

  /// Opens [url] after the earlier links. A link that does not open does
  /// not stop the next one.
  void open(String url) =>
      _last = _last.then((_) => _open(url)).catchError((Object _) {});
}

/// Shows the folder picker of macOS with [prompt], and gives the POSIX
/// path of the chosen folder, or null when the person cancels. It runs
/// only when the person selects "Open a backup folder…" (GH-72) or
/// "Choose folder…" (GH-71 step 1b). [prompt] is a fixed text of the app
/// with no quote, and goes to AppleScript as an argument, not as code.
Future<String?> pickFolderOnMac(String prompt) async {
  final result = await Process.run('osascript', [
    '-e',
    'on run argv',
    '-e',
    'POSIX path of (choose folder with prompt (item 1 of argv))',
    '-e',
    'end run',
    prompt,
  ]);
  if (result.exitCode != 0) return null;
  final path = '${result.stdout}'.trim();
  if (path.isEmpty) return null;
  return path.length > 1 && path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;
}

/// The controller of the installed app on this computer. [vault] replaces
/// the vault of the system, and [binary] the bundled `atode`, for a test.
Future<DesktopController> openDesktop({
  required Map<String, String> environment,
  required String executable,
  required String operatingSystem,
  TokenVault? vault,
  String? binary,
}) async {
  final variables = desktopEnvironment(environment);
  final name = variables[appProfileVariable] ?? 'desktop';
  final service = openProfileService(
    name,
    environment: variables,
    vault: vault,
    build: 'desktop/$desktopVersion',
  );
  final mcpProfile = Profile.resolve(
    name: variables[mcpProfileVariable] ?? 'mcp',
    environment: variables,
    operatingSystem: operatingSystem,
  );
  final installationId = await service.settings.installationId(Random.secure());
  return DesktopController(
    service: service,
    defaultServerUrl: defaultServerUrl,
    browserSignIn: () => BrowserSignIn(
      listen: listenLoopback,
      openUrl: openInBrowser,
      post: postForm,
      label: desktopLabel(operatingSystem),
      clientId: HandoffClients.desktop,
      installationId: installationId,
    ),
    tokenSignIn: (token) =>
        PastedTokenSignIn(readToken: () async => token, open: service.open),
    post: postForm,
    mcp: BundledMcp(
      binary: binary ?? bundledBinaryPath(executable, operatingSystem),
      profile: mcpProfile,
      environment: variables,
    ),
    // GH-71: iCloud Drive is on macOS only. The device name holds the
    // profile, so a test profile never deletes a backup of the app.
    backup: operatingSystem == 'macos'
        ? (sync, report) => DesktopBackup(
            area: service.area,
            findPlace: () => icloudBackupPlace(
              home: variables['HOME'] ?? '',
              environment: variables,
            ),
            device: name == 'desktop' ? 'desktop-macos' : 'desktop-macos-$name',
            sync: sync,
            report: report,
            articles: service.backupArticles,
            home: variables['HOME'],
          )
        : null,
    pickFolder: operatingSystem == 'macos' ? pickFolderOnMac : null,
  );
}
