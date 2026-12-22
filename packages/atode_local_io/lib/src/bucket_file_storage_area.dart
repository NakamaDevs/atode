import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:atode_local/atode_local.dart';

import 'link_catalog.dart';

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
final class BucketFileStorageArea
    implements PartitionedStorageArea, LinkCatalogArea, KeyListArea {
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

  File _bucketFile(int bucket) => File(bucketPath(folder, bucket));

  late final _catalog = LinkCatalog(
    folder: folder,
    bucketCount: bucketCount,
    keyPrefix: bucketPrefix,
    prepare: _prepare,
    fileCreated: fileCreated,
  );

  @override
  Future<LinkSnapshot> linkSnapshot(LinkView view) =>
      _serial(() => _catalog.snapshot(view));

  /// The bytes of bucket files that the last [linkSnapshot] read for its
  /// index.
  int get lastScannedBytes => _catalog.lastScannedBytes;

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
    Uint8List? bytes;
    try {
      bytes = file.readAsBytesSync();
    } on PathNotFoundException {
      bytes = null;
    }
    _lastReadLength = bytes?.length;
    final places = <String, int>{};
    if (bytes != null) {
      clean = bytes.isEmpty || bytes.last == _lineEnd;
      for (final (start, stop) in _linesOf(bytes)) {
        lines++;
        Object? change;
        try {
          change = jsonDecode(
            utf8.decode(
              Uint8List.sublistView(bytes, start, stop),
              allowMalformed: true,
            ),
          );
        } on FormatException {
          continue;
        }
        if (change is! List || change.isEmpty || change[0] is! String) {
          continue;
        }
        final key = change[0] as String;
        if (change.length == 1) {
          values.remove(key);
          places.remove(key);
        } else {
          values[key] = change[1];
          places[key] = _Bucket.place(start, stop - start);
        }
      }
    }
    _buckets[bucket] = _Bucket(places, lines, clean, await _stamp(file));
    return values;
  }

  static const _lineEnd = 0x0a;

  /// The start and the end of each line of [bytes], with no line end.
  static Iterable<(int, int)> _linesOf(Uint8List bytes) sync* {
    var start = 0;
    while (start < bytes.length) {
      var stop = bytes.indexOf(_lineEnd, start);
      if (stop < 0) stop = bytes.length;
      yield (start, stop);
      start = stop + 1;
    }
  }

  var _shared = Uint8List(0);

  /// The bytes of [file] in one buffer that each call uses again, so a scan
  /// of each bucket file does not leave the size of the library as garbage.
  /// They are valid until the next call.
  Uint8List _readShared(File file) {
    final open = file.openSync();
    try {
      final size = open.lengthSync();
      if (_shared.length < size) _shared = Uint8List(size + size ~/ 4);
      var count = 0;
      while (count < size) {
        final read = open.readIntoSync(_shared, count, size);
        if (read == 0) break;
        count += read;
      }
      return Uint8List.sublistView(_shared, 0, count);
    } finally {
      open.closeSync();
    }
  }

  /// Finds the keys of [bucket] and their lines, with no decode of a value
  /// (GH-108 Decision 12). A line that a crash cut can look complete here.
  /// [_readLines] then fails on it, and the caller reads the full file.
  Future<_Bucket> _scanKeys(int bucket) async {
    final file = _bucketFile(bucket);
    // Before the read: a change during it gives another stamp later.
    final stamp = await _stamp(file);
    final Uint8List bytes;
    try {
      bytes = _readShared(file);
    } on PathNotFoundException {
      return _buckets[bucket] = _Bucket({}, 0, true, null);
    }
    final places = <String, int>{};
    var lines = 0;
    for (final (start, stop) in _linesOf(bytes)) {
      lines++;
      // A line is `["key",value]` or `["key"]`.
      if (stop - start < 4 ||
          bytes[start] != 0x5b ||
          bytes[start + 1] != 0x22 ||
          bytes[stop - 1] != 0x5d) {
        continue;
      }
      var end = start + 2;
      while (end < stop && bytes[end] != 0x22) {
        end += bytes[end] == 0x5c ? 2 : 1;
      }
      if (end + 1 >= stop) continue;
      final String key;
      try {
        key = jsonDecode(
          utf8.decode(
            Uint8List.sublistView(bytes, start + 1, end + 1),
            allowMalformed: true,
          ),
        ) as String;
      } on FormatException {
        continue;
      }
      if (bytes[end + 1] == 0x2c) {
        places[key] = _Bucket.place(start, stop - start);
      } else {
        places.remove(key);
      }
    }
    return _buckets[bucket] = _Bucket(
      places,
      lines,
      bytes.isEmpty || bytes.last == _lineEnd,
      stamp,
    );
  }

  /// The values of the stored [keys] of [bucket], each from its own line
  /// (GH-108 Decision 12). Null when a line is not what [info] says: the
  /// caller then reads the full file.
  Map<String, Object?>? _readLines(
    int bucket,
    _Bucket info,
    List<String> keys,
  ) {
    final values = <String, Object?>{};
    try {
      final file = _bucketFile(bucket).openSync();
      try {
        for (final key in keys) {
          final place = info.places[key];
          if (place == null) continue;
          file.setPositionSync(_Bucket.offsetOf(place));
          final change = jsonDecode(
            utf8.decode(
              file.readSync(_Bucket.lengthOf(place)),
              allowMalformed: true,
            ),
          );
          if (change is! List || change.length < 2 || change[0] != key) {
            return null;
          }
          values[key] = change[1];
        }
      } finally {
        file.closeSync();
      }
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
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
      return _scanKeys(bucket);
    }
    return known;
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
        if (info.places.containsKey(key)) key,
    ];
    if (put.isEmpty && gone.isEmpty) return;
    final file = _bucketFile(bucket);
    final places = {...info.places, for (final key in put.keys) key: 0};
    gone.forEach(places.remove);
    if (places.isEmpty) {
      if (await file.exists()) await file.delete();
      _buckets[bucket] = _Bucket({}, 0, true, null);
      return;
    }
    final newLines = put.length + gone.length;
    if (info.lines + newLines > 2 * places.length + 64) {
      // Too many old lines: write the file again with one line a key.
      final values = await _readBucket(bucket)
        ..addAll(put);
      gone.forEach(values.remove);
      await _prepare();
      final temporary = File('${file.path}.$pid.tmp');
      await _create(temporary);
      final out = BytesBuilder(copy: false);
      final places = <String, int>{};
      for (final entry in values.entries) {
        final line = utf8.encode(jsonEncode([entry.key, entry.value]));
        places[entry.key] = _Bucket.place(out.length, line.length);
        out
          ..add(line)
          ..addByte(_lineEnd);
      }
      await temporary.writeAsBytes(out.takeBytes(), flush: true);
      await temporary.rename(file.path);
      _buckets[bucket] = _Bucket(
        places,
        values.length,
        true,
        await _stamp(file),
      );
      return;
    }
    await _prepare();
    if (info.stamp == null) await _create(file);
    final start = info.stamp?.$1 ?? 0;
    final out = BytesBuilder(copy: false);
    if (!info.clean) out.addByte(_lineEnd);
    for (final entry in put.entries) {
      final line = utf8.encode(jsonEncode([entry.key, entry.value]));
      places[entry.key] = _Bucket.place(start + out.length, line.length);
      out
        ..add(line)
        ..addByte(_lineEnd);
    }
    for (final key in gone) {
      out
        ..add(utf8.encode(jsonEncode([key])))
        ..addByte(_lineEnd);
    }
    final size = start + out.length;
    await file.writeAsBytes(
      out.takeBytes(),
      mode: FileMode.append,
      flush: true,
    );
    final stamp = await _stamp(file);
    if (stamp?.$1 == size) {
      _buckets[bucket] = _Bucket(places, info.lines + newLines, true, stamp);
    } else {
      // Another process wrote the file at the same time, so the places are
      // not known. The next use reads the file again.
      _buckets.remove(bucket);
    }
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
        if (!entry.value.any(info.places.containsKey)) continue;
        final direct = _readLines(entry.key, info, entry.value);
        final values = direct ?? await _readBucket(entry.key);
        for (final key in entry.value) {
          if (values.containsKey(key)) found[key] = values[key];
        }
      }
      return found;
    });
  }

  @override
  Future<List<String>> keysWithPrefix(String prefix) {
    if (!prefix.startsWith(bucketPrefix)) {
      throw ArgumentError.value(prefix, 'prefix', 'is not a bucket prefix');
    }
    return _serial(
      () async => [
        for (var bucket = 0; bucket < bucketCount; bucket++)
          for (final key in (await _info(bucket)).places.keys)
            if (key.startsWith(prefix)) key,
      ],
    );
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
  _Bucket(this.places, this.lines, this.clean, this.stamp);

  static const _lengthBits = 26;

  /// The place of a line as one integer, which needs no object of its own.
  /// A line of 64 MiB or more gets a short place, so its read fails and
  /// the caller reads the full file.
  static int place(int offset, int length) =>
      offset << _lengthBits | min(length, (1 << _lengthBits) - 1);

  static int offsetOf(int place) => place >> _lengthBits;

  static int lengthOf(int place) => place & ((1 << _lengthBits) - 1);

  /// The keys that have a value, each with the [place] of its line.
  final Map<String, int> places;

  /// The lines of the file.
  final int lines;

  /// Whether the file ends with a full line.
  final bool clean;

  /// The size and the time of the file when the area last read or wrote
  /// it, or null when there is no file.
  final (int, DateTime)? stamp;
}
