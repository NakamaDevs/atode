import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../sync/storage_area.dart';
import 'file_storage_area.dart';

/// One named set of a token, a server URL, and a local copy of the links
/// (GH34-AC9). The terminal uses `default`; the Alfred workflow `alfred`.
final class Profile {
  Profile._(this.name, this.folder);

  /// The name of the profile that a command uses when none is given.
  static const defaultName = 'default';

  static final _nameForm = RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$');

  /// The profile [name] in the data folder of this user:
  ///
  /// - `$ATODE_HOME/<name>` when `ATODE_HOME` is an absolute path.
  /// - macOS: `~/Library/Application Support/atode/<name>`.
  /// - Other systems: `$XDG_DATA_HOME/atode/<name>`, where an unset or
  ///   relative `XDG_DATA_HOME` means `~/.local/share`.
  ///
  /// Throws [FormatException] for a name that is not 1 to 32 lowercase
  /// letters, digits, `-`, or `_`, or for an `ATODE_HOME` that is not
  /// absolute, and [StateError] when the environment has no home folder.
  factory Profile.resolve({
    required String name,
    required Map<String, String> environment,
    required String operatingSystem,
  }) {
    checkName(name);
    final context = p.Context(style: p.Style.posix);
    String? absolute(String key) {
      final value = environment[key];
      return value != null && context.isAbsolute(value) ? value : null;
    }

    final override = environment['ATODE_HOME'];
    if (override != null && override.isNotEmpty) {
      // A relative path must not fall back to the real folder: a test that
      // sets it wrong would then write to the data of the person.
      if (!context.isAbsolute(override)) {
        throw const FormatException('ATODE_HOME must be an absolute path.');
      }
      return Profile._(name, Directory(context.join(override, name)));
    }
    final home = absolute('HOME');
    if (home == null) {
      throw StateError('HOME is not set, so there is no folder for Atode.');
    }
    final data = operatingSystem == 'macos'
        ? context.join(home, 'Library', 'Application Support')
        : absolute('XDG_DATA_HOME') ?? context.join(home, '.local', 'share');
    return Profile._(name, Directory(context.join(data, 'atode', name)));
  }

  /// Throws [FormatException] when [name] is not a profile name. The name
  /// is a folder name and a vault account, so it is a simple word.
  static void checkName(String name) {
    if (!_nameForm.hasMatch(name)) {
      throw const FormatException(
        'A profile name has 1 to 32 lowercase letters, digits, "-", or "_", '
        'and starts with a letter or a digit.',
      );
    }
  }

  final String name;

  /// The folder of the profile. It may not exist yet.
  final Directory folder;
}

/// The settings of a profile that are not secret: the server URL, and the
/// MCP switch of the desktop app. The token is in the vault, never here
/// (GH34-AC5).
final class ProfileSettings {
  ProfileSettings(this.area);

  static const key = 'atode.config.v1';

  /// The field of the MCP switch (GH30-AC14a). Only `false` turns the
  /// server off.
  static const mcpEnabledField = 'mcp_enabled';

  final StorageArea area;

  Future<Map<String, Object?>> _read() async {
    final value = await area.get(key);
    return value is Map
        ? {for (final entry in value.entries) '${entry.key}': entry.value}
        : {};
  }

  /// The server URL with a trailing slash, or null before a sign-in.
  Future<String?> serverUrl() async {
    final url = (await _read())['serverUrl'];
    return url is String && url.isNotEmpty ? url : null;
  }

  /// Stores [url] and keeps the other settings.
  Future<void> setServerUrl(String url) async =>
      area.set(key, {...await _read(), 'serverUrl': url});

  /// A random name of this profile for the server, made at the first
  /// browser sign-in. With it a second sign-in reuses the entry in the
  /// device list (GH53-AC27). It is not a secret.
  Future<String> installationId(Random random) async {
    final settings = await _read();
    final stored = settings['installationId'];
    if (stored is String &&
        RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(stored)) {
      return stored;
    }
    final id = base64Url
        .encode([for (var i = 0; i < 16; i++) random.nextInt(256)])
        .replaceAll('=', '');
    await area.set(key, {...settings, 'installationId': id});
    return id;
  }

  /// Whether `atode mcp serve` may run for this profile. The desktop app
  /// owns the switch; a missing field means on (GH30-AC14a).
  Future<bool> mcpEnabled() async => (await _read())[mcpEnabledField] != false;

  /// Stores the MCP switch and keeps the other settings.
  Future<void> setMcpEnabled(bool enabled) async =>
      area.set(key, {...await _read(), mcpEnabledField: enabled});

  Future<void> clear() => area.remove(key);
}

/// A [StepLock] for one profile folder that also holds a lock on the file
/// `lock` in it, so two `atode` processes, such as a terminal and the
/// Alfred workflow, never write the store at the same time.
///
/// The system ties this lock to the process. It does not keep two
/// [ProfileLock] objects of one process apart, so a program opens one
/// service for each profile.
final class ProfileLock implements StepLock {
  ProfileLock(this.folder);

  final Directory folder;
  final _serial = SerialLock();

  @override
  Future<T> run<T>(Future<T> Function() step) => _serial.run(() async {
    await ensurePrivateFolder(folder);
    final path = p.join(folder.path, 'lock');
    final isNew = !File(path).existsSync();
    final file = await File(path).open(mode: FileMode.append);
    try {
      if (isNew) setMode(path, 0x180);
      await file.lock(FileLock.blockingExclusive);
      try {
        return await step();
      } finally {
        await file.unlock();
      }
    } finally {
      await file.close();
    }
  });
}
