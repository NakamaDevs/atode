import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';

/// A [StorageArea] in memory that behaves like `chrome.storage.local`.
///
/// It waits before each read and write, so calls interleave, and it stores
/// and returns deep JSON copies, as Chrome clones stored values.
final class FakeStorageArea implements StorageArea {
  final values = <String, String>{};
  var writes = 0;

  @override
  Future<Object?> get(String key) async {
    await Future<void>.delayed(Duration.zero);
    final json = values[key];
    return json == null ? null : jsonDecode(json);
  }

  @override
  Future<void> set(String key, Object? value) async {
    await Future<void>.delayed(Duration.zero);
    values[key] = jsonEncode(value);
    writes++;
  }

  @override
  Future<void> remove(String key) async {
    await Future<void>.delayed(Duration.zero);
    values.remove(key);
    writes++;
  }
}
