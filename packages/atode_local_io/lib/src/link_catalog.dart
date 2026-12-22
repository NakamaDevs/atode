import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';

import 'link_scan.dart';

/// The index of the links in the bucket files of a folder (GH-108).
///
/// For each stored key it keeps 26 bytes: the saved time, a hash of the
/// key, the state, and the place of its line. It holds no link, so a list
/// of 300,000 links costs about 8 MB, and a page reads only its own lines.
///
/// The index is also in the file [fileName]. The file is a cache: it can be
/// deleted at any time. A start compares each bucket file with it and reads
/// only what changed (GH108-AC4).
final class LinkCatalog {
  LinkCatalog({
    required this.folder,
    required this.bucketCount,
    required this.keyPrefix,
    this.prepare,
    this.fileCreated,
  });

  static const fileName = 'links.index';

  final String folder;
  final int bucketCount;
  final String keyPrefix;

  /// Runs before the index file is written.
  final Future<void> Function()? prepare;

  /// Runs for the new index file while it is empty (GH77-AC26).
  final void Function(String path)? fileCreated;

  /// A change with more bytes than this is read in another isolate, so the
  /// window goes on.
  static const _inlineBytes = 128 * 1024;

  /// The index file is written again after this many new bytes. A start
  /// reads at most this much again.
  static const _saveBytes = 4 * 1024 * 1024;

  String get _path => '$folder/$fileName';

  _Index? _index;
  var _unsaved = 0;

  /// The bytes of bucket files that the last [snapshot] read for the index.
  int lastScannedBytes = 0;

  /// The view of the links stored now. The caller runs one call at a time,
  /// and no write of its own at the same time.
  Future<LinkSnapshot> snapshot(LinkView view) async {
    final index = await _refresh();
    return _CatalogSnapshot(this, index, index.positions(view));
  }

  Future<_Index> _refresh() async {
    final known = _index ??=
        _Index.load(_path, bucketCount) ?? _Index.empty(bucketCount);
    final work = <_Work>[];
    for (var bucket = 0; bucket < bucketCount; bucket++) {
      final path = bucketPath(folder, bucket);
      final stat = FileStat.statSync(path);
      final missing = stat.type == FileSystemEntityType.notFound;
      final size = missing ? 0 : stat.size;
      final time = missing ? 0 : stat.modified.microsecondsSinceEpoch;
      final old = known.files[bucket];
      if (old.size == size && old.time == time) continue;
      final from = size > old.size && old.end > 0 && _sameStart(path, old)
          ? old.end
          : 0;
      work.add(_Work(bucket, path, from, size, time));
    }
    lastScannedBytes = work.fold(0, (sum, w) => sum + w.size - w.from);
    if (work.isEmpty) return known;
    final prefix = keyPrefix;
    final next = lastScannedBytes <= _inlineBytes
        ? _merge(folder, known, work, [_scan(work, prefix)])
        : await _refreshApart(folder, known, work, prefix);
    _index = next;
    _unsaved += lastScannedBytes;
    if (_unsaved > _saveBytes || known.length == 0) {
      await _save(next);
      _unsaved = 0;
    }
    return next;
  }

  /// Static, so the isolate gets only these values.
  static Future<_Index> _refreshApart(
    String folder,
    _Index known,
    List<_Work> work,
    String prefix,
  ) => Isolate.run(() async {
    final total = work.fold(0, (sum, w) => sum + w.size - w.from);
    final count = total < 16 * 1024 * 1024
        ? 1
        : max(1, min(4, Platform.numberOfProcessors - 2));
    final parts = [for (var i = 0; i < count; i++) <_Work>[]];
    for (var i = 0; i < work.length; i++) {
      parts[i % count].add(work[i]);
    }
    final scans = count == 1
        ? [_scan(work, prefix)]
        : await Future.wait([
            for (final part in parts) _scanApart(part, prefix),
          ]);
    return _merge(folder, known, work, scans);
  });

  static Future<_Scan> _scanApart(List<_Work> part, String prefix) =>
      Isolate.run(() => _scan(part, prefix));

  Future<void> _save(_Index index) async {
    try {
      await prepare?.call();
      final temporary = File('$_path.$pid.tmp');
      await temporary.writeAsBytes(const []);
      fileCreated?.call(temporary.path);
      await temporary.writeAsBytes(index.encode());
      await temporary.rename(_path);
    } on FileSystemException {
      // The file is a cache. The next start makes the index again.
    }
  }

  /// Whether the file of [old] only grew: its first bytes and the bytes
  /// before its known end are the same. A file that got small again has
  /// other offsets, so one of them differs.
  static bool _sameStart(String path, _FileMark old) {
    try {
      final file = File(path).openSync();
      try {
        return _checkOf(file, old.end) == old.check;
      } finally {
        file.closeSync();
      }
    } on FileSystemException {
      return false;
    }
  }

  static const _checkBytes = 256;

  static int _checkOf(RandomAccessFile file, int end) {
    final count = min(_checkBytes, end);
    file.setPositionSync(0);
    final head = file.readSync(count);
    file.setPositionSync(end - count);
    return _hashBytes(file.readSync(count), _hashBytes(head));
  }
}

/// The path of a bucket file in [folder].
String bucketPath(String folder, int bucket) =>
    '$folder/bucket-${bucket.toRadixString(16).padLeft(2, '0')}.jsonl';

/// FNV-1a, 64 bits.
int _hashBytes(List<int> bytes, [int hash = 0xcbf29ce484222325]) {
  for (var i = 0; i < bytes.length; i++) {
    hash = (hash ^ bytes[i]) * 0x100000001b3;
  }
  return hash;
}

int _hashKey(String key) => _hashBytes(utf8.encode(key));

/// What the index knows of one bucket file.
final class _FileMark {
  const _FileMark(this.size, this.time, this.end, this.check);

  static const none = _FileMark(0, 0, 0, 0);

  final int size;
  final int time;

  /// The offset after the last full line that the index has.
  final int end;

  /// The hash of the first bytes and of the bytes before [end].
  final int check;
}

/// One bucket file to read from [from].
final class _Work {
  const _Work(this.bucket, this.path, this.from, this.size, this.time);

  final int bucket;
  final String path;
  final int from;
  final int size;
  final int time;
}

/// One stored key of a scan. [line] is null for a removed key.
final class _Entry {
  const _Entry(
    this.hash,
    this.key,
    this.saved,
    this.meta,
    this.offset,
    this.line,
  );

  final int hash;
  final String key;
  final int saved;
  final int meta;
  final int offset;
  final int? line;
}

typedef _Scan = ({List<_Entry> entries, Map<int, _FileMark> files});

const _bucketMask = 0xff;
const _readBit = 0x100;
const _archivedBit = 0x200;

/// The value is not a link, so no view has it.
const _unreadableBit = 0x400;

/// Reads the lines of [work]. The last line of a key wins.
_Scan _scan(List<_Work> work, String prefix) {
  final entries = <_Entry>[];
  final files = <int, _FileMark>{};
  for (final item in work) {
    final last = <String, _Entry>{};
    var end = item.from;
    var check = 0;
    try {
      final file = File(item.path).openSync();
      try {
        file.setPositionSync(item.from);
        final bytes = file.readSync(item.size - item.from);
        var start = 0;
        while (true) {
          final stop = bytes.indexOf(0x0a, start);
          if (stop < 0) break;
          final entry = _entryOf(
            Uint8List.sublistView(bytes, start, stop),
            item.bucket,
            item.from + start,
            prefix,
          );
          if (entry != null) last[entry.key] = entry;
          start = stop + 1;
        }
        end = item.from + start;
        check = end == 0 ? 0 : LinkCatalog._checkOf(file, end);
      } finally {
        file.closeSync();
      }
    } on PathNotFoundException {
      end = 0;
    }
    entries.addAll(last.values);
    files[item.bucket] = _FileMark(item.size, item.time, end, check);
  }
  return (entries: entries, files: files);
}

/// The change of one line, or null when it is not readable.
_Entry? _entryOf(Uint8List line, int bucket, int offset, String prefix) {
  final change = _decodeLine(line);
  if (change == null) return null;
  final stored = change[0] as String;
  final key = stored.startsWith(prefix)
      ? stored.substring(prefix.length)
      : stored;
  final hash = _hashKey(key);
  if (change.length == 1) return _Entry(hash, key, 0, bucket, offset, null);
  final link = stored.startsWith(prefix) ? _linkOf(change[1]) : null;
  return _Entry(
    hash,
    key,
    link?.savedAt.microsecondsSinceEpoch ?? 0,
    bucket |
        (link == null ? _unreadableBit : 0) |
        ((link?.isRead ?? false) ? _readBit : 0) |
        ((link?.isArchived ?? false) ? _archivedBit : 0),
    offset,
    line.length,
  );
}

List<Object?>? _decodeLine(Uint8List line) {
  try {
    final change = jsonDecode(utf8.decode(line, allowMalformed: true));
    if (change is List && change.isNotEmpty && change[0] is String) {
      return change;
    }
  } on FormatException {
    // A crash can leave a part of a line.
  }
  return null;
}

Link? _linkOf(Object? value) {
  if (value is! Map<String, Object?>) return null;
  try {
    return Link.fromJson(value);
  } on FormatException {
    return null;
  }
}

/// [known] with the changes of [scans]. An entry of a bucket file that was
/// read from its start goes when the file no longer has it.
_Index _merge(
  String folder,
  _Index known,
  List<_Work> work,
  List<_Scan> scans,
) {
  final again = {
    for (final item in work)
      if (item.from == 0) item.bucket,
  };
  final added =
      <_Entry>[
        for (final scan in scans)
          for (final entry in scan.entries)
            if (entry.line != null) entry,
      ]..sort((a, b) {
        final byTime = b.saved.compareTo(a.saved);
        return byTime != 0 ? byTime : a.key.compareTo(b.key);
      });
  // The hash and the bucket, as one key can only be in its own bucket.
  final changed = {
    for (final scan in scans)
      for (final entry in scan.entries) entry.hash,
  };
  final kept = Uint32List(known.length);
  var keptCount = 0;
  for (var i = 0; i < known.length; i++) {
    if (again.contains(known.meta[i] & _bucketMask)) continue;
    if (changed.contains(known.hash[i])) continue;
    kept[keptCount++] = i;
  }
  final next = _Index(
    Int64List(keptCount + added.length),
    Int64List(keptCount + added.length),
    Uint32List(keptCount + added.length),
    Uint32List(keptCount + added.length),
    Uint16List(keptCount + added.length),
    [...known.files],
  );
  for (final scan in scans) {
    scan.files.forEach((bucket, mark) => next.files[bucket] = mark);
  }
  var i = 0;
  var k = 0;
  void keep(int until) {
    while (k < until) {
      next.copy(i++, known, kept[k++]);
    }
  }

  for (final entry in added) {
    // The first kept entry that comes after this one. Only links with the
    // same saved time need their keys from the disk.
    keep(
      _firstNotBefore(
        k,
        keptCount,
        entry.saved,
        entry.key,
        (at) => known.saved[kept[at]],
        (at) => known.keyAt(folder, kept[at]),
      ),
    );
    next
      ..saved[i] = entry.saved
      ..hash[i] = entry.hash
      ..offset[i] = entry.offset
      ..line[i] = entry.line!
      ..meta[i] = entry.meta;
    i++;
  }
  keep(keptCount);
  return next;
}

/// The first index from [low] to [high] whose entry is not before the
/// place of [saved] and [key] in the list order.
int _firstNotBefore(
  int low,
  int high,
  int saved,
  String key,
  int Function(int index) savedAt,
  String? Function(int index) keyAt,
) {
  while (low < high) {
    final middle = (low + high) >> 1;
    final other = savedAt(middle);
    final before = other != saved
        ? other > saved
        : (keyAt(middle) ?? '').compareTo(key) < 0;
    if (before) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

/// The entries of every stored key, in list order. It never changes after
/// [_merge] made it, so a snapshot can keep it.
final class _Index {
  _Index(this.saved, this.hash, this.offset, this.line, this.meta, this.files);

  factory _Index.empty(int bucketCount) => _Index(
    Int64List(0),
    Int64List(0),
    Uint32List(0),
    Uint32List(0),
    Uint16List(0),
    List.filled(bucketCount, _FileMark.none),
  );

  /// "ATODEIX1" as bytes.
  static const _magic = 0x3158494544_4f5441;

  /// The saved time, in microseconds since the epoch.
  final Int64List saved;
  final Int64List hash;
  final Uint32List offset;

  /// The length of the line, with no line end.
  final Uint32List line;

  /// The bucket and the state bits.
  final Uint16List meta;
  final List<_FileMark> files;

  int get length => saved.length;

  void copy(int to, _Index from, int at) {
    saved[to] = from.saved[at];
    hash[to] = from.hash[at];
    offset[to] = from.offset[at];
    line[to] = from.line[at];
    meta[to] = from.meta[at];
  }

  final _positions = <LinkView, Uint32List>{};

  /// The entries of [view], in list order.
  Uint32List positions(LinkView view) => _positions[view] ??= () {
    final found = Uint32List(length);
    var count = 0;
    for (var i = 0; i < length; i++) {
      final bits = meta[i];
      if (bits & _unreadableBit == 0 &&
          view.has(
            isRead: bits & _readBit != 0,
            isArchived: bits & _archivedBit != 0,
          )) {
        found[count++] = i;
      }
    }
    return found.sublist(0, count);
  }();

  /// The normalized url of the entry [at], from its line.
  String? keyAt(String folder, int at) =>
      readLinks(folder, [at]).single?.normalizedUrl;

  /// The links of the entries [ats]. A line that another program moved is
  /// found again by the hash of its key (GH108-AC6).
  List<Link?> readLinks(String folder, List<int> ats) {
    final found = List<Link?>.filled(ats.length, null);
    final byBucket = <int, List<int>>{};
    for (var i = 0; i < ats.length; i++) {
      byBucket.putIfAbsent(meta[ats[i]] & _bucketMask, () => []).add(i);
    }
    byBucket.forEach((bucket, wanted) {
      final RandomAccessFile file;
      try {
        file = File(bucketPath(folder, bucket)).openSync();
      } on FileSystemException {
        return;
      }
      try {
        final moved = <int, int>{};
        for (final i in wanted) {
          final at = ats[i];
          file.setPositionSync(offset[at]);
          final link = _linkWith(
            hash[at],
            _decodeLine(file.readSync(line[at])),
          );
          if (link == null) {
            moved[hash[at]] = i;
          } else {
            found[i] = link;
          }
        }
        if (moved.isEmpty) return;
        file.setPositionSync(0);
        final all = file.readSync(file.lengthSync());
        var start = 0;
        while (start < all.length) {
          var stop = all.indexOf(0x0a, start);
          if (stop < 0) stop = all.length;
          final change = _decodeLine(Uint8List.sublistView(all, start, stop));
          start = stop + 1;
          if (change == null) continue;
          final i = moved[_hashStored(change[0] as String)];
          if (i == null) continue;
          found[i] = change.length == 1 ? null : _linkOf(change[1]);
        }
      } finally {
        file.closeSync();
      }
    });
    return found;
  }

  /// The entries of [ats], in the same order, whose link [match] accepts
  /// (GH-95). It reads the lines and decodes no link. A line that another
  /// program moved is found again, as in [readLinks].
  Uint32List matching(String folder, Uint32List ats, LinkMatch match) {
    final scan = LineScan(match);
    // The entries of each bucket, as places in [ats], with no list for each.
    final counts = Uint32List(files.length + 1);
    for (final at in ats) {
      counts[(meta[at] & _bucketMask) + 1]++;
    }
    for (var bucket = 0; bucket < files.length; bucket++) {
      counts[bucket + 1] += counts[bucket];
    }
    final next = Uint32List.fromList(counts);
    final order = Uint32List(ats.length);
    for (var i = 0; i < ats.length; i++) {
      order[next[meta[ats[i]] & _bucketMask]++] = i;
    }
    final accepted = Uint8List(ats.length);
    var buffer = Uint8List(0);
    for (var bucket = 0; bucket < files.length; bucket++) {
      final from = counts[bucket];
      final to = counts[bucket + 1];
      if (from == to) continue;
      final Uint8List bytes;
      try {
        final file = File(bucketPath(folder, bucket)).openSync();
        try {
          final size = file.lengthSync();
          if (buffer.length < size) buffer = Uint8List(size + size ~/ 4);
          bytes = Uint8List.sublistView(
            buffer,
            0,
            file.readIntoSync(buffer, 0, size),
          );
        } finally {
          file.closeSync();
        }
      } on FileSystemException {
        continue;
      }
      final moved = <int, int>{};
      for (var i = from; i < to; i++) {
        final at = ats[order[i]];
        final start = offset[at];
        final stop = start + line[at];
        final result = stop > bytes.length
            ? null
            : scan.accepts(
                bytes,
                start,
                stop,
                (key) => _hashBytes(key) == hash[at],
              );
        if (result == null) {
          // Another program moved the line, or it has another form.
          moved[hash[at]] = order[i];
        } else if (result) {
          accepted[order[i]] = 1;
        }
      }
      if (moved.isEmpty) continue;
      final last = <int, bool>{};
      for (var start = 0; start < bytes.length;) {
        var stop = bytes.indexOf(0x0a, start);
        if (stop < 0) stop = bytes.length;
        final change = _decodeLine(Uint8List.sublistView(bytes, start, stop));
        start = stop + 1;
        if (change == null) continue;
        final key = _hashStored(change[0] as String);
        if (!moved.containsKey(key)) continue;
        final link = change.length == 1 ? null : _linkOf(change[1]);
        last[key] = link != null && match.has(link);
      }
      last.forEach((key, has) {
        if (has) accepted[moved[key]!] = 1;
      });
    }
    var count = 0;
    final found = Uint32List(ats.length);
    for (var i = 0; i < ats.length; i++) {
      if (accepted[i] == 1) found[count++] = ats[i];
    }
    return found.sublist(0, count);
  }

  static int _hashStored(String stored) => _hashKey(
    stored.startsWith(KeyedLinkStore.keyPrefix)
        ? stored.substring(KeyedLinkStore.keyPrefix.length)
        : stored,
  );

  static Link? _linkWith(int hash, List<Object?>? change) =>
      change == null ||
          change.length < 2 ||
          _hashStored(change[0] as String) != hash
      ? null
      : _linkOf(change[1]);

  /// The index as bytes: the magic, the length, a checksum of the rest,
  /// the marks of the files, and the five lists.
  Uint8List encode() {
    final head = Int64List(3 + 4 * files.length);
    for (var i = 0; i < files.length; i++) {
      final mark = files[i];
      head[3 + 4 * i] = mark.size;
      head[4 + 4 * i] = mark.time;
      head[5 + 4 * i] = mark.end;
      head[6 + 4 * i] = mark.check;
    }
    final out = BytesBuilder(copy: false)
      ..add(Uint8List.sublistView(head))
      ..add(Uint8List.sublistView(saved))
      ..add(Uint8List.sublistView(hash))
      ..add(Uint8List.sublistView(offset))
      ..add(Uint8List.sublistView(line))
      ..add(Uint8List.sublistView(meta));
    final bytes = out.takeBytes();
    ByteData.sublistView(bytes)
      ..setInt64(0, _magic, Endian.host)
      ..setInt64(8, length, Endian.host)
      ..setInt64(16, _sum(bytes), Endian.host);
    return bytes;
  }

  /// A checksum of the bytes after the header, by words of 16 bits.
  static int _sum(Uint8List bytes) {
    final words = Uint16List.sublistView(bytes, 24, bytes.length & ~1);
    var sum = words.length;
    for (var i = 0; i < words.length; i++) {
      sum = (sum ^ words[i]) * 0x100000001b3;
    }
    return sum;
  }

  /// The index in the file [path], or null when it is missing, damaged, or
  /// of another version (GH108-AC5).
  static _Index? load(String path, int bucketCount) {
    final Uint8List bytes;
    try {
      bytes = File(path).readAsBytesSync();
    } on FileSystemException {
      return null;
    }
    final marks = 24 + 32 * bucketCount;
    if (bytes.length < marks) return null;
    final data = ByteData.sublistView(bytes);
    final length = data.getInt64(8, Endian.host);
    if (data.getInt64(0, Endian.host) != _magic ||
        length < 0 ||
        bytes.length != marks + 26 * length ||
        data.getInt64(16, Endian.host) != _sum(bytes)) {
      return null;
    }
    int mark(int bucket, int field) =>
        data.getInt64(24 + 32 * bucket + 8 * field, Endian.host);
    final hashes = marks + 8 * length;
    final offsets = hashes + 8 * length;
    final lines = offsets + 4 * length;
    final metas = lines + 4 * length;
    return _Index(
      Int64List.sublistView(bytes, marks, hashes),
      Int64List.sublistView(bytes, hashes, offsets),
      Uint32List.sublistView(bytes, offsets, lines),
      Uint32List.sublistView(bytes, lines, metas),
      Uint16List.sublistView(bytes, metas),
      [
        for (var bucket = 0; bucket < bucketCount; bucket++)
          _FileMark(
            mark(bucket, 0),
            mark(bucket, 1),
            mark(bucket, 2),
            mark(bucket, 3),
          ),
      ],
    );
  }
}

final class _CatalogSnapshot implements LinkSnapshot {
  _CatalogSnapshot(this._catalog, this._index, this._positions);

  final LinkCatalog _catalog;
  final _Index _index;
  final Uint32List _positions;

  @override
  int get length => _positions.length;

  @override
  Future<List<Link?>> read(int start, int count) async {
    final from = min(start, length);
    return _index.readLinks(
      _catalog.folder,
      _positions.sublist(from, min(from + count, length)),
    );
  }

  @override
  Future<LinkSnapshot> matching(LinkMatch match) async => _CatalogSnapshot(
    _catalog,
    _index,
    _index.matching(_catalog.folder, _positions, match),
  );

  @override
  Future<int> indexOf(LinkPlace place) async => _firstNotBefore(
    0,
    length,
    place.savedAt.microsecondsSinceEpoch,
    place.normalizedUrl,
    (at) => _index.saved[_positions[at]],
    (at) => _index.keyAt(_catalog.folder, _positions[at]),
  );
}
