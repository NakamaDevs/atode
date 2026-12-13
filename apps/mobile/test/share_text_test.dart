import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/share_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('V2-AC7 the URL comes from the text, the title from the subject', () {
    final found = linkFromShare(
      SharedItem(
        text: 'Read this https://example.com/a?b=1 now',
        subject: 'A synthetic page',
      ),
    );
    expect(found?.url, 'https://example.com/a?b=1');
    expect(found?.title, 'A synthetic page');
  });

  test('V2-AC7 with no subject, the title is the text around the URL', () {
    final found = linkFromShare(
      SharedItem(text: 'Synthetic: Offline first\nhttps://example.org/x'),
    );
    expect(found?.url, 'https://example.org/x');
    expect(found?.title, 'Synthetic: Offline first');
  });

  test('V2-AC7 a URL alone has an empty title', () {
    final found = linkFromShare(SharedItem(text: 'https://example.net/'));
    expect(found?.url, 'https://example.net/');
    expect(found?.title, '');
  });

  test('V2-AC7 trailing punctuation is not part of the URL', () {
    final found = linkFromShare(
      SharedItem(text: 'See (https://example.com/page).'),
    );
    expect(found?.url, 'https://example.com/page');
  });

  test('V2-AC7 a closing bracket that belongs to the URL stays', () {
    const wiki = 'https://en.wikipedia.org/wiki/Python_(programming_language)';
    expect(linkFromShare(SharedItem(text: wiki))?.url, wiki);
    expect(linkFromShare(SharedItem(text: 'See ($wiki).'))?.url, wiki);
    expect(linkFromShare(SharedItem(text: '[$wiki]'))?.url, wiki);
  });

  test('V2-AC7 a separate url field wins over the text', () {
    final found = linkFromShare(
      SharedItem(url: 'https://example.com/u', text: 'https://example.org/t'),
    );
    expect(found?.url, 'https://example.com/u');
  });

  test('V2-AC7 a text with no http or https URL gives nothing', () {
    expect(linkFromShare(SharedItem(text: 'no link here')), isNull);
    expect(linkFromShare(SharedItem(text: 'ftp://example.com/f')), isNull);
    expect(linkFromShare(SharedItem()), isNull);
  });
}
