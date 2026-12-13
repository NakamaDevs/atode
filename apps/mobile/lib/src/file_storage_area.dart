import 'dart:convert';
import 'dart:io';

import 'package:atode_local/atode_local.dart';

/// A [StorageArea] that keeps each key in `<key>.json` in [folder]
/// (V2-AC6).
///
/// A write goes to a temporary file, then a rename, so a crash leaves the
/// old value or the new one. On Android, [folder] is in the app's private
/// `filesDir`, which no other app can read.
final class FileStorageArea implements StorageArea {
  FileStorageArea(this.folder);

  final String folder;

  static final _key = RegExp(r'^[A-Za-z0-9._-]+$');

  File _file(String key) {
    if (!_key.hasMatch(key) || key.startsWith('.')) {
      throw ArgumentError.value(key, 'key', 'is not a plain file name');
    }
    return File('$folder/$key.json');
  }

  @override
  Future<Object?> get(String key) async {
    final file = _file(key);
    if (!await file.exists()) return null;
    return jsonDecode(await file.readAsString());
  }

  @override
  Future<void> set(String key, Object? value) async {
    final file = _file(key);
    await Directory(folder).create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(file.path);
  }

  @override
  Future<void> remove(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }
}
