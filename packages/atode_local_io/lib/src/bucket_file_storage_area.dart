import 'dart:convert';
import 'dart:io';

import 'package:atode_local/atode_local.dart';

/// A [KeyedStorageArea] in a folder of files, for a library of 150,000
/// links (GH-77).
///
/// A key that starts with [bucketPrefix] lives in one of [bucketCount]
/// bucket files, `bucket-<two hex digits>.jsonl`. A hash of the key
/// selects the file. Each line of the file is one change: `["key",value]`
/// stores a value and `["key"]` removes it. The last line of a key wins.
/// So a write adds lines and does not write the file again, and a read of
/// one link reads one small file, not the library.
///
/// The area keeps the keys of each bucket that it touched in memory, so a
/// write of new keys reads no file. When a file has more than two lines
/// for each key, the next write makes it small again.
///
/// Every other key is one file, `<key>.json`, as in the stores before this
/// one, so the settings and the old single link value stay readable. Such
/// a write goes to a temporary file and then a rename.
///
/// A crash can leave a part of a line at the end of a bucket file. A line
/// that is not readable is left out, and the next write starts a new line.
/// A write of many keys is not one step: after a crash, some keys can have
/// the new value and some the old one. The sync loop saves its place after
/// the write, so it pulls that page again. Calls run one after another in
/// this object. Use one object for one folder in a process.
final class BucketFileStorageArea implements KeyedStorageArea {
  BucketFileStorageArea(this.folder, {required this.bucketPrefix}) {
    if (bucketPrefix.isEmpty) {
      throw ArgumentError.value(bucketPrefix, 'bucketPrefix', 'is empty');
    }
  }

  /// The number of bucket files. Do not change it: a key must stay in its
  /// file.
  static const bucketCount = 256;

  final String folder;

  /// The start of the keys that live in bucket files.
  final String bucketPrefix;

  static final _plain = RegExp(r'^[A-Za-z0-9._-]+$');

  final _buckets = <int, _Bucket>{};
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  bool _inBucket(String key) => key.startsWith(bucketPrefix);

  /// The bucket of [key]: FNV-1a over its UTF-8 bytes, 32 bits.
  static int bucketOf(String key) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(key)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return (hash ^ (hash >> 16)) & (bucketCount - 1);
  }

  File _bucketFile(int bucket) =>
      File('$folder/bucket-${bucket.toRadixString(16).padLeft(2, '0')}.jsonl');

  File _plainFile(String key) {
    if (!_plain.hasMatch(key) ||
        key.startsWith('.') ||
        key.startsWith('bucket-')) {
      throw ArgumentError.value(key, 'key', 'is not a plain file name');
    }
    return File('$folder/$key.json');
  }

  /// The values of one bucket file, and what the area remembers of it.
  Future<Map<String, Object?>> _readBucket(int bucket) async {
    final file = _bucketFile(bucket);
    final values = <String, Object?>{};
    var lines = 0;
    var clean = true;
    if (await file.exists()) {
      final text = await file.readAsString();
      clean = text.isEmpty || text.endsWith('\n');
      for (final line in const LineSplitter().convert(text)) {
        lines++;
        Object? change;
        try {
          change = jsonDecode(line);
        } on FormatException {
          continue;
        }
        if (change is! List || change.isEmpty || change[0] is! String) {
          continue;
        }
        final key = change[0] as String;
        if (change.length == 1) {
          values.remove(key);
        } else {
          values[key] = change[1];
        }
      }
    }
    _buckets[bucket] = _Bucket(values.keys.toSet(), lines, clean);
    return values;
  }

  /// What the area remembers of [bucket]; reads the file the first time.
  Future<_Bucket> _info(int bucket) async {
    if (_buckets[bucket] == null) await _readBucket(bucket);
    return _buckets[bucket]!;
  }

  Future<void> _writePlain(File file, Object? value) async {
    await Directory(folder).create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(file.path);
  }

  /// Stores [put] and removes [remove] in [bucket].
  Future<void> _changeBucket(
    int bucket,
    Map<String, Object?> put,
    List<String> remove,
  ) async {
    final info = await _info(bucket);
    final gone = [
      for (final key in remove)
        if (info.keys.contains(key)) key,
    ];
    if (put.isEmpty && gone.isEmpty) return;
    final file = _bucketFile(bucket);
    final keysAfter = {...info.keys, ...put.keys}..removeAll(gone);
    if (keysAfter.isEmpty) {
      if (await file.exists()) await file.delete();
      _buckets[bucket] = _Bucket({}, 0, true);
      return;
    }
    final newLines = put.length + gone.length;
    if (info.lines + newLines > 2 * keysAfter.length + 64) {
      // Too many old lines: write the file again with one line a key.
      final values = await _readBucket(bucket)
        ..addAll(put);
      gone.forEach(values.remove);
      await Directory(folder).create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        [
          for (final entry in values.entries)
            '${jsonEncode([entry.key, entry.value])}\n',
        ].join(),
        flush: true,
      );
      await temporary.rename(file.path);
      _buckets[bucket] = _Bucket(values.keys.toSet(), values.length, true);
      return;
    }
    await Directory(folder).create(recursive: true);
    final text = StringBuffer(info.clean ? '' : '\n');
    for (final entry in put.entries) {
      text.writeln(jsonEncode([entry.key, entry.value]));
    }
    for (final key in gone) {
      text.writeln(jsonEncode([key]));
    }
    await file.writeAsString(
      text.toString(),
      mode: FileMode.append,
      flush: true,
    );
    _buckets[bucket] = _Bucket(keysAfter, info.lines + newLines, true);
  }

  Future<Object?> _readPlain(String key) async {
    final file = _plainFile(key);
    if (!await file.exists()) return null;
    return jsonDecode(await file.readAsString());
  }

  @override
  Future<Object?> get(String key) async => (await getMany([key]))[key];

  @override
  Future<void> set(String key, Object? value) => setMany({key: value});

  @override
  Future<void> remove(String key) => removeMany([key]);

  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) {
    final wanted = keys.toList();
    for (final key in wanted) {
      if (!_inBucket(key)) _plainFile(key);
    }
    return _serial(() async {
      final found = <String, Object?>{};
      final byBucket = <int, List<String>>{};
      for (final key in wanted) {
        if (_inBucket(key)) {
          byBucket.putIfAbsent(bucketOf(key), () => []).add(key);
        } else if (await _plainFile(key).exists()) {
          found[key] = await _readPlain(key);
        }
      }
      for (final entry in byBucket.entries) {
        // A bucket that has none of the keys needs no read of its file.
        final info = await _info(entry.key);
        if (!entry.value.any(info.keys.contains)) continue;
        final values = await _readBucket(entry.key);
        for (final key in entry.value) {
          if (values.containsKey(key)) found[key] = values[key];
        }
      }
      return found;
    });
  }

  /// Every stored key that starts with [prefix], with its value. A
  /// [prefix] that does not start with [bucketPrefix] finds only keys
  /// outside the buckets.
  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) => _serial(() async {
    final found = <String, Object?>{};
    if (prefix.startsWith(bucketPrefix)) {
      for (var bucket = 0; bucket < bucketCount; bucket++) {
        for (final entry in (await _readBucket(bucket)).entries) {
          if (entry.key.startsWith(prefix)) found[entry.key] = entry.value;
        }
      }
      return found;
    }
    final directory = Directory(folder);
    if (!await directory.exists()) return found;
    await for (final entity in directory.list()) {
      final name = entity.uri.pathSegments.last;
      if (entity is! File || !name.endsWith('.json')) continue;
      final key = name.substring(0, name.length - '.json'.length);
      if (key.startsWith('bucket-') || !key.startsWith(prefix)) continue;
      found[key] = jsonDecode(await entity.readAsString());
    }
    return found;
  });

  @override
  Future<void> setMany(Map<String, Object?> items) => _change(items, const []);

  @override
  Future<void> removeMany(Iterable<String> keys) =>
      _change(const {}, keys.toList());

  Future<void> _change(Map<String, Object?> put, List<String> remove) {
    for (final key in [...put.keys, ...remove]) {
      if (!_inBucket(key)) _plainFile(key);
    }
    return _serial(() async {
      final puts = <int, Map<String, Object?>>{};
      final removes = <int, List<String>>{};
      for (final entry in put.entries) {
        if (_inBucket(entry.key)) {
          puts.putIfAbsent(bucketOf(entry.key), () => {})[entry.key] =
              entry.value;
        } else {
          await _writePlain(_plainFile(entry.key), entry.value);
        }
      }
      for (final key in remove) {
        if (_inBucket(key)) {
          removes.putIfAbsent(bucketOf(key), () => []).add(key);
        } else {
          final file = _plainFile(key);
          if (await file.exists()) await file.delete();
        }
      }
      for (final bucket in {...puts.keys, ...removes.keys}) {
        await _changeBucket(
          bucket,
          puts[bucket] ?? const {},
          removes[bucket] ?? const [],
        );
      }
    });
  }
}

/// What the area remembers of one bucket file.
final class _Bucket {
  _Bucket(this.keys, this.lines, this.clean);

  /// The keys that have a value.
  final Set<String> keys;

  /// The lines of the file.
  final int lines;

  /// Whether the file ends with a full line.
  final bool clean;
}
