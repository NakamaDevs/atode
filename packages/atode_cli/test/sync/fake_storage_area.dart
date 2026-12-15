import 'dart:convert';

import 'package:atode_cli/src/sync/storage_area.dart';

/// A [KeyedStorageArea] in memory. It waits before each read and write, so
/// calls interleave, and it stores and returns deep JSON copies.
final class FakeStorageArea implements KeyedStorageArea {
  final values = <String, String>{};
  var reads = 0;
  var writes = 0;

  /// How many times a caller read every key with one prefix (GH77-AC51).
  var prefixReads = 0;

  /// The keys of each `getMany` call, in order (GH77-AC51).
  final manyReads = <List<String>>[];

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

  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) async {
    await Future<void>.delayed(Duration.zero);
    reads++;
    final list = keys.toList();
    manyReads.add(list);
    return {
      for (final key in list)
        if (values[key] case final json?) key: jsonDecode(json),
    };
  }

  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) async {
    await Future<void>.delayed(Duration.zero);
    reads++;
    prefixReads++;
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
    writes++;
  }

  @override
  Future<void> removeMany(Iterable<String> keys) async {
    await Future<void>.delayed(Duration.zero);
    keys.forEach(values.remove);
    writes++;
  }
}
