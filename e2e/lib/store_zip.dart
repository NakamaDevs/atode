/// The built ZIP files of the extension, checked against their SHA-256
/// (GH84-AC2), for the E2E and for the Store images.
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The repository root. The tests run in `e2e/`.
final _root = p.normalize(p.join(Directory.current.path, '..'));
final _storeDir = p.join(_root, 'build', 'store');

/// The version of the extension in its pubspec.
String pubspecVersion() {
  final pubspec = File(
    p.join(_root, 'apps', 'chrome_extension', 'pubspec.yaml'),
  ).readAsStringSync();
  return RegExp(
    r'^version:\s*(\S+)\s*$',
    multiLine: true,
  ).firstMatch(pubspec)!.group(1)!;
}

/// The Store ZIP of this version, after its line in SHA256SUMS matches.
File checkedStoreZip(String version) => checkedZip(
  File(p.join(_storeDir, 'atode-chrome-extension-$version-store.zip')),
);

/// The GitHub ZIP of this version, after its line in SHA256SUMS matches.
File checkedGitHubZip(String version) => checkedZip(
  File(p.join(_root, 'build', 'atode-chrome-extension-$version.zip')),
);

/// [zip], after its line in build/store/SHA256SUMS matches.
File checkedZip(File zip) {
  final name = p.basename(zip.path);
  final sums = File(p.join(_storeDir, 'SHA256SUMS'));
  if (!zip.existsSync() || !sums.existsSync()) {
    throw StateError(
      '${zip.path} or its SHA256SUMS is missing. Run mise run extension:release first.',
    );
  }
  final line = sums.readAsLinesSync().firstWhere(
    (line) => line.endsWith('  $name'),
    orElse: () => throw StateError('SHA256SUMS has no line for $name.'),
  );
  final actual = sha256.convert(zip.readAsBytesSync()).toString();
  if (line.split('  ').first != actual) {
    throw StateError('$name does not match its SHA-256 in SHA256SUMS.');
  }
  return zip;
}

/// Unpacks [zip] to a new temporary folder.
Future<Directory> unpack(File zip) async {
  final folder = Directory.systemTemp.createTempSync('atode-store-zip-');
  final unzip = await Process.run('unzip', ['-q', zip.path, '-d', folder.path]);
  if (unzip.exitCode != 0) throw StateError('unzip failed: ${unzip.stderr}');
  return folder;
}
