import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:atode_backup/atode_backup.dart' show FileDigest;
import 'package:crypto/crypto.dart';

/// Writes a zip file to disk, one entry after the other (GH-106).
///
/// It holds no entry in memory, only the name, size, and checksum of each.
/// A file with more than 65,535 entries or 4 GiB gets the ZIP64 records:
/// an account can have more articles than a plain zip can list.
final class ZipFileWriter {
  ZipFileWriter._(this._file);

  static Future<ZipFileWriter> create(File file) async =>
      ZipFileWriter._(await file.open(mode: FileMode.writeOnly));

  final RandomAccessFile _file;
  final _entries =
      <({List<int> name, int crc, int packed, int size, int offset})>[];
  var _offset = 0;

  static const _max32 = 0xffffffff;
  static const _max16 = 0xffff;

  /// 1980-01-01, the first date of the format. The manifest has the time.
  static const _date = 0x21;

  /// Adds the entry [name] with the bytes of [content], and returns the
  /// size and the SHA-256 of them.
  ///
  /// Throws [StateError] for an entry of 4 GiB or more.
  Future<FileDigest> add(String name, Stream<List<int>> content) async {
    final nameBytes = utf8.encode(name);
    final start = _offset;
    // The checksum and the sizes come after the content is known.
    await _write(_local(nameBytes, 0, 0, 0));
    final dataStart = _offset;
    final packed = _Chunks();
    final deflate = ZLibEncoder(raw: true).startChunkedConversion(packed);
    final hash = _Digest();
    final sha = sha256.startChunkedConversion(hash);
    var crc = 0xffffffff;
    var size = 0;
    await for (final chunk in content) {
      crc = _crc(crc, chunk);
      size += chunk.length;
      sha.add(chunk);
      deflate.add(chunk);
      await _write(packed.take());
    }
    deflate.close();
    sha.close();
    await _write(packed.take());
    crc ^= 0xffffffff;
    final packedSize = _offset - dataStart;
    if (size >= _max32 || packedSize >= _max32) {
      throw StateError('A file of the export is too large.');
    }
    await _file.setPosition(start);
    await _file.writeFrom(_local(nameBytes, crc, packedSize, size));
    await _file.setPosition(_offset);
    _entries.add((
      name: nameBytes,
      crc: crc,
      packed: packedSize,
      size: size,
      offset: start,
    ));
    return (bytes: size, sha256: '${hash.value}');
  }

  /// Writes the list of the entries and closes the file.
  Future<void> finish() async {
    final start = _offset;
    var out = _Fields();
    for (final entry in _entries) {
      final far = entry.offset >= _max32;
      out
        ..u32(0x02014b50)
        ..u16(far ? 45 : 20)
        ..u16(far ? 45 : 20)
        ..u16(0x0800)
        ..u16(8)
        ..u16(0)
        ..u16(_date)
        ..u32(entry.crc)
        ..u32(entry.packed)
        ..u32(entry.size)
        ..u16(entry.name.length)
        ..u16(far ? 12 : 0)
        ..u16(0)
        ..u16(0)
        ..u16(0)
        ..u32(0)
        ..u32(far ? _max32 : entry.offset)
        ..bytes(entry.name);
      if (far) {
        out
          ..u16(1)
          ..u16(8)
          ..u64(entry.offset);
      }
      if (out.length > 1 << 16) {
        await _write(out.take());
        out = _Fields();
      }
    }
    await _write(out.take());
    final size = _offset - start;
    final count = _entries.length;
    final end = _Fields();
    if (count >= _max16 || start >= _max32 || size >= _max32) {
      final record = _offset;
      end
        ..u32(0x06064b50)
        ..u64(44)
        ..u16(45)
        ..u16(45)
        ..u32(0)
        ..u32(0)
        ..u64(count)
        ..u64(count)
        ..u64(size)
        ..u64(start)
        ..u32(0x07064b50)
        ..u32(0)
        ..u64(record)
        ..u32(1);
    }
    end
      ..u32(0x06054b50)
      ..u16(0)
      ..u16(0)
      ..u16(count >= _max16 ? _max16 : count)
      ..u16(count >= _max16 ? _max16 : count)
      ..u32(size >= _max32 ? _max32 : size)
      ..u32(start >= _max32 ? _max32 : start)
      ..u16(0);
    await _write(end.take());
    await _file.flush();
    await _file.close();
  }

  /// Closes the file of a job that stopped.
  Future<void> abort() async {
    try {
      await _file.close();
    } on FileSystemException {
      // It is closed already.
    }
  }

  Future<void> _write(List<int> bytes) async {
    if (bytes.isEmpty) return;
    await _file.writeFrom(bytes);
    _offset += bytes.length;
  }

  static Uint8List _local(List<int> name, int crc, int packed, int size) =>
      (_Fields()
            ..u32(0x04034b50)
            ..u16(20)
            ..u16(0x0800) // The name is UTF-8.
            ..u16(8)
            ..u16(0)
            ..u16(_date)
            ..u32(crc)
            ..u32(packed)
            ..u32(size)
            ..u16(name.length)
            ..u16(0)
            ..bytes(name))
          .take();
}

/// Little-endian fields of the zip records.
final class _Fields {
  final _out = BytesBuilder(copy: false);

  int get length => _out.length;
  void u16(int v) => _out.add([v & 0xff, (v >> 8) & 0xff]);
  void u32(int v) {
    u16(v & 0xffff);
    u16((v >> 16) & 0xffff);
  }

  void u64(int v) {
    u32(v & 0xffffffff);
    u32(v >>> 32);
  }

  void bytes(List<int> v) => _out.add(v);
  Uint8List take() => _out.takeBytes();
}

final class _Chunks extends ByteConversionSinkBase {
  final _out = BytesBuilder();

  @override
  void add(List<int> chunk) => _out.add(chunk);

  @override
  void close() {}

  Uint8List take() => _out.takeBytes();
}

final class _Digest implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

final _crcTable = Uint32List.fromList([
  for (var i = 0; i < 256; i++)
    [for (var k = 0; k < 8; k++) k]
        .fold(i, (int c, _) => (c & 1) == 1 ? 0xedb88320 ^ (c >> 1) : c >> 1),
]);

int _crc(int crc, List<int> bytes) {
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xff] ^ (crc >> 8);
  }
  return crc;
}
