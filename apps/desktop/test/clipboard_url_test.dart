import 'package:atode_desktop/src/clipboard_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GH30-AC9 takes an http or https URL from the clipboard text', () {
    expect(
      urlFromClipboard('https://example.com/a?b=1'),
      'https://example.com/a?b=1',
    );
    expect(
      urlFromClipboard('  http://example.com/  \n'),
      'http://example.com/',
    );
    expect(
      urlFromClipboard('Read this: https://example.com/post, it is good.'),
      'https://example.com/post',
    );
  });

  test('GH30-AC9 text with no http or https URL gives nothing', () {
    expect(urlFromClipboard(null), isNull);
    expect(urlFromClipboard(''), isNull);
    expect(urlFromClipboard('just some words'), isNull);
    expect(urlFromClipboard('ftp://example.com/file'), isNull);
    expect(urlFromClipboard('mailto:ada@example.com'), isNull);
    expect(urlFromClipboard('https://'), isNull);
  });
}
