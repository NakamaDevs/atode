import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:path/path.dart' as p;

/// What the app knows about the `mcp` profile of the bundled binary.
final class McpStatus {
  const McpStatus({
    required this.available,
    required this.signedIn,
    this.serverUrl,
    this.message,
  });

  /// Whether the bundled `atode` binary is there.
  final bool available;
  final bool signedIn;
  final String? serverUrl;

  /// A line for the person when the check did not work.
  final String? message;
}

/// The local MCP server as the app sees it (GH30-AC13, GH30-AC14): the
/// switch, the set-up line, and the sign-in of its profile.
///
/// The app never reads the token of the `mcp` profile. The bundled binary
/// signs in and checks its own Keychain entry, so macOS asks for no
/// password.
abstract interface class McpControl {
  /// The line that adds the server to Claude Code.
  String get setupLine;

  /// Whether the switch is on. A missing field means on.
  Future<bool> enabled();

  /// Writes `mcp_enabled` to the settings of the profile.
  Future<void> setEnabled(bool on);

  Future<McpStatus> status();

  /// Runs the browser sign-in of the bundled binary for [serverUrl].
  /// Returns null on success, or a message for the person.
  Future<String?> signIn(String serverUrl);
}

/// The path of the bundled binary for the app binary [executable]
/// (GH30-AC12): `Contents/Resources/bin/atode` in the macOS app, and
/// `bin/atode` beside the app binary on Linux.
String bundledBinaryPath(String executable, String operatingSystem) {
  final folder = p.dirname(executable);
  return operatingSystem == 'macos'
      ? p.normalize(p.join(folder, '..', 'Resources', 'bin', 'atode'))
      : p.join(folder, 'bin', 'atode');
}

/// The line that adds the bundled server to Claude Code.
String mcpSetupLine(String binary, String profile) {
  final extra = profile == 'mcp' ? '' : ' --profile $profile';
  return 'claude mcp add atode -- "$binary" mcp serve$extra';
}

/// The [McpControl] of the installed app.
final class BundledMcp implements McpControl {
  BundledMcp({
    required this.binary,
    required this.profile,
    required this.environment,
  });

  final String binary;

  /// The profile of the MCP server, `mcp` unless a test names another.
  final Profile profile;

  /// The environment of the binary. It never holds `ATODE_TOKEN`.
  final Map<String, String> environment;

  late final _area = FileStorageArea(profile.folder);
  late final _lock = ProfileLock(profile.folder);
  late final _settings = ProfileSettings(_area);

  @override
  String get setupLine => mcpSetupLine(binary, profile.name);

  @override
  Future<bool> enabled() => _settings.mcpEnabled();

  // The binary writes the same settings in a sign-in, so the write takes
  // the lock of the profile as the CLI does.
  @override
  Future<void> setEnabled(bool on) =>
      _lock.run(() => _settings.setMcpEnabled(on));

  @override
  Future<McpStatus> status() async {
    if (!File(binary).existsSync()) {
      return const McpStatus(
        available: false,
        signedIn: false,
        message: 'This build has no bundled atode binary.',
      );
    }
    final result = await _run(['whoami', '--profile', profile.name, '--json']);
    final serverUrl = await _settings.serverUrl();
    return switch (result.exitCode) {
      ExitCodes.success => McpStatus(
        available: true,
        signedIn: true,
        serverUrl: serverUrl,
      ),
      ExitCodes.server => McpStatus(
        available: true,
        signedIn: true,
        serverUrl: serverUrl,
        message: 'The server did not answer, so the sign-in is not checked.',
      ),
      _ => const McpStatus(available: true, signedIn: false),
    };
  }

  @override
  Future<String?> signIn(String serverUrl) async {
    final result = await _run([
      'login',
      '--profile',
      profile.name,
      '--server',
      serverUrl,
      '--json',
    ]);
    if (result.exitCode == ExitCodes.success) return null;
    return _errorMessage(result.stderr) ??
        'The sign-in of the MCP server failed (exit code ${result.exitCode}).';
  }

  Future<ProcessResult> _run(List<String> arguments) => Process.run(
    binary,
    arguments,
    environment: environment,
    includeParentEnvironment: false,
  );

  /// The `message` of the JSON error document, which never holds a token.
  static String? _errorMessage(Object? stderr) {
    try {
      final document = jsonDecode('$stderr');
      if (document is Map) {
        final error = document['error'];
        if (error is Map && error['message'] is String) {
          return error['message'] as String;
        }
        if (document['message'] is String) return document['message'] as String;
      }
    } on FormatException {
      // Not JSON: show no text of the process.
    }
    return null;
  }
}
