@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:test/test.dart';

import 'format_test.dart' show createdAt, records;
import 'support/fake_article_store.dart';

void main() {
  late Directory root;
  late ArticleMirror mirror;
  late FakeArticleStore store;
  const one = 'https://example.com/1';
  const two = 'https://example.com/2';

  setUp(() {
    root = Directory.systemTemp.createTempSync('atode-article-test-');
    addTearDown(() => root.deleteSync(recursive: true));
    mirror = ArticleMirror(Directory('${root.path}/profile/articles'));
    store = FakeArticleStore()
      ..add(one, '# Synthetic article 1\n')
      ..add(two, '# Synthetic article 2 with ü\n');
  });

  Future<BackupWritten> backUp() async {
    final result = await BackupFolder(root).write(
      buildBackup(
        records: records(3),
        createdAt: createdAt,
        device: 'desktop-macos',
        appVersion: '0.4.0',
        articles: mirror.articles(),
      ),
    );
    return result as BackupWritten;
  }

  test('GH41-AC43: a backup copies the mirror, byte for byte', () async {
    final update = await mirror.update(store);
    expect(update.read, 2);
    expect(update.count, 2);
    final written = await backUp();
    final file = File('${written.path}/articles/${articleName(two)}.md');
    expect(file.readAsStringSync(), '# Synthetic article 2 with ü\n');
    final manifest = jsonDecode(
      File('${written.path}/manifest.json').readAsStringSync(),
    ) as Map;
    expect(manifest['articleCount'], 2);
    expect(await checkBackupFolder(Directory(written.path)), isEmpty);

    final read = await readBackup(Directory(written.path));
    expect(read.records, hasLength(3));
    expect(read.articles.map((a) => a.normalizedUrl), [one, two]);
    expect(await read.readText(read.articles.last), store.texts[two]!.markdown);
  });

  test('GH41-AC44: a second update reads only the changed articles', () async {
    await mirror.update(store);
    store.reads.clear();
    store.add(one, '# Synthetic article 1, changed\n');
    store.texts.remove(two);
    final update = await mirror.update(store);
    expect(store.reads, [
      [one],
    ]);
    expect(update.read, 1);
    expect(update.removed, 1);
    expect(update.count, 1);
    expect(
      File('${mirror.folder.path}/${articleName(two)}.md').existsSync(),
      isFalse,
    );
    expect(
      File('${mirror.folder.path}/${articleName(one)}.md').readAsStringSync(),
      '# Synthetic article 1, changed\n',
    );
    expect(mirror.articles().map((a) => a.normalizedUrl), [one]);
  });

  test('an update with no change reads no article', () async {
    await mirror.update(store);
    store.reads.clear();
    final update = await mirror.update(store);
    expect(store.reads, isEmpty);
    expect(update.read, 0);
  });

  test('a file that was lost is read again', () async {
    await mirror.update(store);
    File('${mirror.folder.path}/${articleName(one)}.md').deleteSync();
    store.reads.clear();
    await mirror.update(store);
    expect(store.reads, [
      [one],
    ]);
  });

  test('reads go in batches of at most 50 keys', () async {
    for (var i = 0; i < 120; i++) {
      store.add('https://example.com/many/$i', 'text $i');
    }
    await mirror.update(store);
    expect(store.reads, hasLength(3));
    expect(store.reads.map((keys) => keys.length), everyElement(lessThan(51)));
  });

  test('a server with no article store throws, and the mirror stays', () async {
    await mirror.update(store);
    expect(
      () => mirror.update(FakeArticleStore(unsupported: true)),
      throwsA(isA<ArticlesUnsupported>()),
    );
    expect(mirror.articles(), hasLength(2));
  });

  test('GH41-AC45: a backup with a changed byte in an article is damaged, '
      'and the restore refuses it', () async {
    await mirror.update(store);
    final written = await backUp();
    final file = File('${written.path}/articles/${articleName(one)}.md');
    final bytes = file.readAsBytesSync();
    bytes[0] ^= 1;
    file.writeAsBytesSync(bytes);
    expect(await checkBackupFolder(Directory(written.path)), [
      'articles/${articleName(one)}.md has another SHA-256 than the manifest',
    ]);
    expect(
      () => readBackup(Directory(written.path)),
      throwsA(isA<BackupDamaged>()),
    );
  });
}
