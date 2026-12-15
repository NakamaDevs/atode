import 'dart:convert';

import 'storage_area.dart';

/// A [KeyedStorageArea] in memory that behaves like `chrome.storage.local`.
///
/// It waits before each read and write, so calls interleave, and it stores
/// and returns deep JSON copies, as Chrome clones stored values. Each call
/// counts as one read or one write, as each `chrome.storage` call does.
final class FakeStorageArea implements KeyedStorageArea {
  final values = <String, String>{};
  var writes = 0;
  var reads = 0;

  /// The keys of each `set` and `setMany` call, in order (GH76-AC2).
  final writtenKeys = <String>[];

  /// The count of keys of each `setMany` call (GH76-AC3).
  final batchSizes = <int>[];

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
    writtenKeys.add(key);
    writes++;
  }

  @override
  Future<void> remove(String key) async {
    await Future<void>.delayed(Duration.zero);
    values.remove(key);
    writes++;
  }

  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) async {
    await Future<void>.delayed(Duration.zero);
    reads++;
    return {
      for (final key in keys)
        if (values[key] case final json?) key: jsonDecode(json),
    };
  }

  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) async {
    await Future<void>.delayed(Duration.zero);
    reads++;
    return {
      for (final entry in values.entries)
        if (entry.key.startsWith(prefix)) entry.key: jsonDecode(entry.value),
    };
  }

  @override
  Future<void> setMany(Map<String, Object?> items) async {
    await Future<void>.delayed(Duration.zero);
    for (final entry in items.entries) {
      values[entry.key] = jsonEncode(entry.value);
    }
    writtenKeys.addAll(items.keys);
    batchSizes.add(items.length);
    writes++;
  }

  @override
  Future<void> removeMany(Iterable<String> keys) async {
    await Future<void>.delayed(Duration.zero);
    for (final key in keys) {
      values.remove(key);
    }
    writes++;
  }
}
