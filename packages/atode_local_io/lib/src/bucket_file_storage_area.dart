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
/// the write, so it pulls that page again.
///
/// Calls run one after another in this object. Before each use of a
/// bucket, the area compares the size and the time of its file with what
/// it remembers, so it sees a write of another process (GH77-AC25). Two
/// processes must not write at the same time: the caller holds a lock
/// between processes, as the CLI does with its profile lock.
final class BucketFileStorageArea implements PartitionedStorageArea {
  /// With [plain], the keys outside the buckets go to that area, and
  /// [getPrefixed] reads bucket keys only. [prepareFolder] runs before a
  /// write, in place of the creation of the folder. [fileCreated] runs
  /// for each new bucket file while it is empty, so a client can set its
  /// permissions before the file has content (GH77-AC26).
  BucketFileStorageArea(
    this.folder, {
    required this.bucketPrefix,
    this.plain,
    this.prepareFolder,
    this.fileCreated,
  }) {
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

  /// The area of the keys outside the buckets, or null for plain files in
  /// [folder].
  final StorageArea? plain;

  /// Runs before a write, in place of the creation of [folder].
  final Future<void> Function()? prepareFolder;

  /// Runs for each new bucket file while it is empty.
  final void Function(String path)? fileCreated;

  Future<void> _prepare() =>
      prepareFolder?.call() ?? Directory(folder).create(recursive: true);

  /// Makes [file] new and empty, and tells the client.
  Future<void> _create(File file) async {
    await file.writeAsString('');
    fileCreated?.call(file.path);
  }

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
    if (plain != null) return File('$folder/unused');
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
    // One read, with no check first, and with the call that does not go
    // through the event loop: a list of a large library reads 256 small
    // files, and the other call costs about ten times more for each.
    List<int>? bytes;
    try {
      bytes = file.readAsBytesSync();
    } on PathNotFoundException {
      bytes = null;
    }
    _lastReadLength = bytes?.length;
    if (bytes != null) {
      final text = utf8.decode(bytes, allowMalformed: true);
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
    _buckets[bucket] = _Bucket(
      values.keys.toSet(),
      lines,
      clean,
      await _stamp(file),
    );
    return values;
  }

  /// The byte count of the last file that [_readBucket] read, or null
  /// when there was no file.
  int? _lastReadLength;

  /// The size and the time of [file], or null when it is missing.
  static Future<(int, DateTime)?> _stamp(File file) async {
    final stat = file.statSync();
    if (stat.type == FileSystemEntityType.notFound) return null;
    return (stat.size, stat.modified);
  }

  /// What the area remembers of [bucket]. It reads the file the first
  /// time, and again when another process changed it.
  Future<_Bucket> _info(int bucket) async {
    final known = _buckets[bucket];
    if (known == null || known.stamp != await _stamp(_bucketFile(bucket))) {
      await _readBucket(bucket);
    }
    return _buckets[bucket]!;
  }

  @override
  int get partitionCount => bucketCount;

  static String? _stampText((int, DateTime)? stamp) =>
      stamp == null ? null : '${stamp.$1} ${stamp.$2.microsecondsSinceEpoch}';

  var _unstableReads = 0;

  @override
  Future<String?> partitionStamp(int partition) async =>
      _stampText(await _stamp(_bucketFile(partition)));

  @override
  Future<PartitionRead> readPartition(int partition) => _serial(() async {
    final before = await _stamp(_bucketFile(partition));
    final values = await _readBucket(partition);
    final read = _lastReadLength;
    final after = _buckets[partition]!.stamp;
    return (
      // Another process wrote the file during the read when the stamp
      // changed, or when its size is not the size that was read. The
      // values can then be of either state, so the caller must read again.
      stamp: before == after && after?.$1 == read
          ? _stampText(after)
          : 'changed during read ${_unstableReads++}',
      values: values,
    );
  });

  Future<void> _setPlain(String key, Object? value) async {
    if (plain case final area?) return area.set(key, value);
    final file = _plainFile(key);
    await _prepare();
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
      _buckets[bucket] = _Bucket({}, 0, true, null);
      return;
    }
    final newLines = put.length + gone.length;
    if (info.lines + newLines > 2 * keysAfter.length + 64) {
      // Too many old lines: write the file again with one line a key.
      final values = await _readBucket(bucket)
        ..addAll(put);
      gone.forEach(values.remove);
      await _prepare();
      final temporary = File('${file.path}.$pid.tmp');
      await _create(temporary);
      await temporary.writeAsString(
        [
          for (final entry in values.entries)
            '${jsonEncode([entry.key, entry.value])}\n',
        ].join(),
        flush: true,
      );
      await temporary.rename(file.path);
      _buckets[bucket] = _Bucket(
        values.keys.toSet(),
        values.length,
        true,
        await _stamp(file),
      );
      return;
    }
    await _prepare();
    if (info.stamp == null) await _create(file);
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
    _buckets[bucket] = _Bucket(
      keysAfter,
      info.lines + newLines,
      true,
      await _stamp(file),
    );
  }

  Future<Object?> _readPlain(String key) async {
    if (plain case final area?) return area.get(key);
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
        } else if (await _readPlain(key) case final value?) {
          found[key] = value;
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
    if (plain != null) {
      throw UnsupportedError(
        'This area reads only bucket keys by prefix, not "$prefix".',
      );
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
          await _setPlain(entry.key, entry.value);
        }
      }
      for (final key in remove) {
        if (_inBucket(key)) {
          removes.putIfAbsent(bucketOf(key), () => []).add(key);
        } else if (plain case final area?) {
          await area.remove(key);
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
  _Bucket(this.keys, this.lines, this.clean, this.stamp);

  /// The keys that have a value.
  final Set<String> keys;

  /// The lines of the file.
  final int lines;

  /// Whether the file ends with a full line.
  final bool clean;

  /// The size and the time of the file when the area last read or wrote
  /// it, or null when there is no file.
  final (int, DateTime)? stamp;
}
