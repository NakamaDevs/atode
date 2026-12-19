@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/exports/zip_file_writer.dart';
import 'package:test/test.dart';

/// GH-106: the zip of an export, checked with the `unzip` of the system.
void main() {
  late Directory work;
  late File file;

  setUp(() async {
    work = await Directory.systemTemp.createTemp('atode-zip-test-');
    file = File('${work.path}/a.zip');
  });
  tearDown(() => work.delete(recursive: true));

  Future<String> unzip(List<String> arguments) async {
    final result = await Process.run('unzip', arguments);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    return '${result.stdout}';
  }

  test('the entries come back, with the size and SHA-256 of each', () async {
    final zip = await ZipFileWriter.create(file);
    final big = List.filled(300000, 'Atode ');
    final digest = await zip.add('f/empty', const Stream.empty());
    expect(digest.bytes, 0);
    expect(digest.sha256, startsWith('e3b0c442'));
    await zip.add('f/big.txt', Stream.fromIterable(big.map(utf8.encode)));
    await zip.add('f/日本.md', Stream.value(utf8.encode('こんにちは')));
    await zip.finish();

    await unzip(['-tq', file.path]);
    expect(await unzip(['-p', file.path, 'f/big.txt']), big.join());
    expect(file.lengthSync(), lessThan(100000));
  });

  test('more entries than a plain zip can list', () async {
    final zip = await ZipFileWriter.create(file);
    for (var i = 0; i < 66000; i++) {
      await zip.add('f/$i', Stream.value(const [65]));
    }
    await zip.finish();
    expect(await unzip(['-tq', file.path]), contains('No errors'));
    final listing = await unzip(['-Z1', file.path]);
    expect(LineSplitter.split(listing), hasLength(66000));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
