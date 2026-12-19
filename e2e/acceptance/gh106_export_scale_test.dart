/// GH106-AC8: the export of an account with 150,000 synthetic links, on the
/// local server. It prints the time, the size, and the memory of the server.
/// `mise run e2e` does not run it:
///
///     cd e2e && dart test acceptance/gh106_export_scale_test.dart
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

const links = 150000;

/// The links that have an article of about 5 kB.
const articles = 20000;

void main() {
  test('GH106-AC8: 150,000 links', () async {
    final root = p.normalize(p.join(Directory.current.path, '..'));
    final downloads = Directory(
      p.join(root, 'build', 'e2e-downloads', 'scale-$pid'),
    )..createSync(recursive: true);
    final github = await StubGitHub.start()
      ..userId = 1;
    addTearDown(github.close);
    final server = AtodeServerHarness(
      root,
      serverEnvironment: {
        ...github.serverEnvironment,
        'ATODE_ALLOWED_GITHUB_IDS': '1',
        'ATODE_WEB_DIR': p.join(root, 'build', 'web'),
      },
    );
    await server.setUp();
    addTearDown(server.tearDown);
    await server.start();
    await server.seedLibrary(links, 'https://example.test/');
    await server.sql('''
INSERT INTO article ("linkId", markdown, source, sha256, bytes, "updatedAt")
SELECT id, body, 'synthetic', encode(sha256(convert_to(body, 'UTF8')), 'hex'),
  octet_length(body), now()
FROM (
  SELECT id, '# Synthetic ' || id || chr(10) || repeat(md5(id::text), 160)
    AS body
  FROM link WHERE url LIKE 'https://example.test/%'
  ORDER BY id LIMIT $articles
) AS texts
''');

    final port = Uri.parse(server.url).port;
    final found = await Process.run('lsof', [
      '-nP',
      '-t',
      '-iTCP:$port',
      '-sTCP:LISTEN',
    ]);
    final serverPid = '${found.stdout}'.trim().split('\n').first;
    Future<int> megabytes() async {
      final ps = await Process.run('ps', ['-o', 'rss=', '-p', serverPid]);
      return int.parse('${ps.stdout}'.trim()) ~/ 1024;
    }

    final browser = await puppeteer.launch(
      executablePath: ExtensionHarness.chromePath(),
      headless: true,
    );
    addTearDown(browser.close);
    final page = await browser.newPage();
    await browser.browser.setDownloadBehavior(
      'allow',
      downloadPath: downloads.path,
    );
    await page.goto(
      '${server.url}auth/github/start?return=%2Fdelete-account',
      wait: Until.networkIdle,
    );
    await page.waitForSelector('[data-action="make-backup"]');

    final before = await megabytes();
    var peak = before;
    final clock = Stopwatch()..start();
    await page.click('[data-action="make-backup"]');
    while (await page.$OrNull('[data-action="download-backup"]') == null) {
      final now = await megabytes();
      if (now > peak) peak = now;
      if (clock.elapsed > const Duration(minutes: 3)) fail('No export.');
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final made = clock.elapsedMilliseconds;

    clock.reset();
    await page.click('[data-action="download-backup"]');
    List<File> zips() => [
      for (final file in downloads.listSync().whereType<File>())
        if (file.path.endsWith('.zip')) file,
    ];
    while (zips().isEmpty) {
      if (clock.elapsed > const Duration(minutes: 1)) fail('No download.');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final fetched = clock.elapsedMilliseconds;
    final after = await megabytes();
    if (after > peak) peak = after;

    final zip = zips().single;
    final unzip = await Process.run('unzip', [
      '-q',
      zip.path,
      '-d',
      p.join(downloads.path, 'unpacked'),
    ]);
    expect(unzip.exitCode, 0, reason: '${unzip.stderr}');
    final folder = Directory(p.join(downloads.path, 'unpacked'))
        .listSync()
        .whereType<Directory>()
        .single;
    final backup = await readBackup(folder);
    print(
      'links: ${backup.records.length}\n'
      'articles: ${backup.articles.length}\n'
      'export: $made ms\n'
      'download: $fetched ms\n'
      'zip: ${zip.lengthSync()} bytes\n'
      'links.json: '
      '${File(p.join(folder.path, 'links.json')).lengthSync()} bytes\n'
      'server memory: $before MB before, $peak MB at the peak, '
      '$after MB after the download',
    );
    expect(backup.records, hasLength(links));
    expect(backup.articles, hasLength(articles));
  });
}
