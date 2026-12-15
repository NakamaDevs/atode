@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

import 'harness.dart';

void main() {
  late Harness h;
  const url = 'https://example.com/gh73-article';
  final key = normalizeUrl(url);

  setUp(() => h = Harness());

  test('GH73-AC25: a link with an article gives its Markdown', () async {
    await h.signIn();
    final service = h.service('default');
    await service.save(url, title: 'Synthetic GH-73');
    await service.sync();
    h.articles[key] = '# Synthetic\n\nA synthetic paragraph.';
    final read = await service.readArticle(key);
    expect(read.status, ArticleReadStatus.text);
    expect(read.markdown, '# Synthetic\n\nA synthetic paragraph.');
    expect(h.articleReads, [key]);
  });

  test('GH73-AC26: a link with no article gives none', () async {
    await h.signIn();
    final read = await h.service('default').readArticle(key);
    expect(read.status, ArticleReadStatus.none);
    expect(read.markdown, isNull);
  });

  test('GH73-AC27: no sign-in gives notSignedIn and makes no call', () async {
    final read = await h.service('default').readArticle(key);
    expect(read.status, ArticleReadStatus.notSignedIn);
    expect(h.articleReads, isEmpty);
  });

  test('GH73-AC27: HTTP 404, a server with no article endpoint, gives '
      'serverTooOld', () async {
    await h.signIn();
    // What server 0.14.0 answers for an endpoint that it does not know.
    h.articlesMissing = true;
    final read = await h.service('default').readArticle(key);
    expect(read.status, ArticleReadStatus.serverTooOld);
  });

  test('GH73-AC28: another error gives failed', () async {
    await h.signIn();
    h.articleFailures
      ..add(const SocketException('offline'))
      ..add(ServerpodClientUnknownHttpException('Internal server error', 500));
    final service = h.service('default');
    expect((await service.readArticle(key)).status, ArticleReadStatus.failed);
    expect((await service.readArticle(key)).status, ArticleReadStatus.failed);
  });
}
