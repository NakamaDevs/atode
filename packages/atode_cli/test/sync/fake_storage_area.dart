import 'dart:convert';

import 'package:atode_cli/src/sync/storage_area.dart';

/// A [StorageArea] in memory. It waits before each read and write, so calls
/// interleave, and it stores and returns deep JSON copies.
final class FakeStorageArea implements StorageArea {
  final values = <String, String>{};
  var reads = 0;
  var writes = 0;

  @override
  Future<Object?> get(String key) async {
    await Future<void>.delayed(Duration.zero);
    reads++;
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
