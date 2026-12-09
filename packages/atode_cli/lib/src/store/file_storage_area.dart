import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../sync/storage_area.dart';

final int Function(Pointer<Utf8> path, int mode) _chmod =
    DynamicLibrary.process().lookupFunction<
      Int32 Function(Pointer<Utf8>, Uint32),
      int Function(Pointer<Utf8>, int)
    >('chmod');

/// Sets the permission bits of [path] with `chmod(2)`, with no other
/// process.
void setMode(String path, int mode) {
  final native = path.toNativeUtf8();
  try {
    if (_chmod(native, mode) != 0) {
      throw FileSystemException('Cannot set the mode', path);
    }
  } finally {
    malloc.free(native);
  }
}

/// Creates [folder] when it is missing, and gives it mode `0700`, so only
/// its owner can list or read it (GH34-AC9).
Future<void> ensurePrivateFolder(Directory folder) async {
  await folder.create(recursive: true);
  if ((await folder.stat()).mode & 0x1ff != 0x1c0) {
    setMode(folder.path, 0x1c0);
  }
}

/// A [StorageArea] that keeps each key in the file `<key>.json` of one
/// folder (GH34-AC9).
///
/// The folder has mode `0700` and each file mode `0600`. A write goes to a
/// temporary file first and then replaces the old file, so a stopped write
/// leaves the old file, and a reader in another process sees the old value
/// or the new one, never a part. Two writers of one key must take turns:
/// hold the `ProfileLock` of the folder.
final class FileStorageArea implements StorageArea {
  FileStorageArea(this.folder);

  final Directory folder;

  static final _keyForm = RegExp(r'^[a-z0-9]+([._-][a-z0-9]+)*$');

  File _file(String key) {
    if (!_keyForm.hasMatch(key)) {
      throw ArgumentError.value(key, 'key', 'is not a storage key');
    }
    return File(p.join(folder.path, '$key.json'));
  }

  @override
  Future<Object?> get(String key) async {
    final file = _file(key);
    final String text;
    try {
      text = await file.readAsString();
    } on PathNotFoundException {
      return null;
    }
    return jsonDecode(text);
  }

  @override
  Future<void> set(String key, Object? value) async {
    final file = _file(key);
    await ensurePrivateFolder(folder);
    final temporary = File('${file.path}.$pid.tmp');
    // The file gets its mode while it is empty, then its content.
    await temporary.writeAsString('');
    setMode(temporary.path, 0x180);
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(file.path);
    // Remove what a stopped write of this key left.
    final prefix = '${p.basename(file.path)}.';
    await for (final entity in folder.list()) {
      final name = p.basename(entity.path);
      if (entity is File && name.startsWith(prefix) && name.endsWith('.tmp')) {
        try {
          await entity.delete();
        } on FileSystemException {
          // Another process removed it.
        }
      }
    }
  }

  @override
  Future<void> remove(String key) async {
    final file = _file(key);
    try {
      await file.delete();
    } on PathNotFoundException {
      // Removing a missing key does nothing.
    }
  }
}
