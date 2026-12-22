import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

void main() {
  group('normalizeUrl', () {
    test('M1-AC11: lower-cases the scheme and host, keeps the path case', () {
      expect(
        normalizeUrl('HTTPS://Example.COM/Some/Path'),
        'https://example.com/Some/Path',
      );
    });

    test('M1-AC12: drops default ports and keeps other ports', () {
      expect(normalizeUrl('http://example.com:80/a'), 'http://example.com/a');
      expect(
        normalizeUrl('https://example.com:443/a'),
        'https://example.com/a',
      );
      expect(
        normalizeUrl('https://example.com:8443/a'),
        'https://example.com:8443/a',
      );
      expect(
        normalizeUrl('http://example.com:443/a'),
        'http://example.com:443/a',
      );
    });

    test('M1-AC13: drops the fragment', () {
      expect(
        normalizeUrl('https://example.com/a?b=1#section-2'),
        'https://example.com/a?b=1',
      );
      expect(normalizeUrl('https://example.com/a#'), 'https://example.com/a');
    });

    test('M1-AC14: drops tracking parameters and keeps the others', () {
      const tracking = [
        'utm_source=x',
        'utm_medium=y',
        'utm_campaign=z',
        'utm_anything_else=w',
        'fbclid=1',
        'gclid=2',
        'dclid=3',
        'gbraid=4',
        'wbraid=5',
        'msclkid=6',
        'mc_cid=7',
        'mc_eid=8',
        'igshid=9',
        'yclid=10',
        '_hsenc=11',
        '_hsmi=12',
      ];
      final url = 'https://example.com/a?id=42&${tracking.join('&')}&q=dart';
      expect(normalizeUrl(url), 'https://example.com/a?id=42&q=dart');
    });

    // Two values of `ybp` that YouTube's own links have (GH-102).
    const ybp = 'IgsICxIHc3R1ZGVudDoCCA5KDQgGEgl1bmxpbWl0ZWQ%3D';
    const otherYbp = 'Sg0IBhIJdW5saW1pdGVk4AEB';

    test('GH102-AC1: one key for each ybp of a YouTube plan page', () {
      const page = 'https://www.youtube.com/premium/student';
      for (final url in [page, '$page?ybp=$ybp', '$page?ybp=$otherYbp']) {
        expect(normalizeUrl(url), page);
      }
    });

    test('GH102-AC2: keeps a ybp that can select the page', () {
      const page = 'https://www.youtube.com/premium';
      expect(normalizeUrl('$page?ybp=$ybp'), '$page?ybp=$ybp');
      expect(normalizeUrl('$page/?ybp=$ybp'), '$page/?ybp=$ybp');
      expect(
        normalizeUrl('$page?ybp=$ybp'),
        isNot(normalizeUrl('$page?ybp=$otherYbp')),
      );
    });

    test('GH102-AC3: drops the share and click parameters of YouTube', () {
      const volatile = 'si=a&pp=b&feature=shared&ab_channel=c';
      for (final host in ['www.youtube.com', 'm.youtube.com', 'YouTube.com']) {
        expect(
          normalizeUrl('https://$host/watch?v=1&$volatile&list=2&index=3&t=4s'),
          'https://${host.toLowerCase()}/watch?index=3&list=2&t=4s&v=1',
        );
      }
      expect(
        normalizeUrl('https://youtu.be/1?si=a&t=4'),
        'https://youtu.be/1?t=4',
      );
    });

    test('GH102-AC4: keeps the same names on another host', () {
      const query = 'ab_channel=5&feature=4&pp=3&si=2&ybp=1';
      for (final host in [
        'example.com',
        'notyoutube.com',
        'youtube.com.example.com',
      ]) {
        final url = 'https://$host/premium/student?$query';
        expect(normalizeUrl(url), url);
      }
    });

    test('M1-AC14: keeps a parameter name that is not valid UTF-8', () {
      expect(
        normalizeUrl('https://example.com/?a%FF=1&utm_source=x'),
        'https://example.com/?a%FF=1',
      );
    });

    test(
      'M1-AC15: sorts parameters by name and keeps repeated names in order',
      () {
        expect(
          normalizeUrl('https://example.com/a?b=2&a=1&c=3'),
          normalizeUrl('https://example.com/a?c=3&a=1&b=2'),
        );
        expect(
          normalizeUrl('https://example.com/a?b=2&a=1&c=3'),
          'https://example.com/a?a=1&b=2&c=3',
        );
        expect(
          normalizeUrl('https://example.com/a?tag=z&id=1&tag=a'),
          'https://example.com/a?id=1&tag=z&tag=a',
        );
      },
    );

    test('M1-AC16: no ? for an empty query, and / for an empty path', () {
      expect(
        normalizeUrl('https://example.com/a?utm_source=x'),
        'https://example.com/a',
      );
      expect(normalizeUrl('https://example.com/a?'), 'https://example.com/a');
      expect(normalizeUrl('https://example.com'), 'https://example.com/');
      expect(
        normalizeUrl('https://example.com?id=1'),
        'https://example.com/?id=1',
      );
    });

    test('M1-AC11: lower-cases a Unicode host', () {
      expect(normalizeUrl('https://bücher.de/a'), 'https://b%C3%BCcher.de/a');
      expect(
        normalizeUrl('https://BÜCHER.de/a'),
        normalizeUrl('https://bücher.de/a'),
      );
    });

    test('M1-AC17: ignores surrounding spaces', () {
      expect(
        normalizeUrl('  https://example.com/a \n'),
        'https://example.com/a',
      );
    });

    test('M1-AC18: rejects anything but an absolute http or https URL', () {
      for (final bad in [
        '',
        '   ',
        'example.com/a',
        '/relative/path',
        'ftp://example.com/file',
        'chrome://extensions',
        'javascript:alert(1)',
        'mailto:someone@example.com',
        'https://',
        'http://exa mple.com',
      ]) {
        expect(
          () => normalizeUrl(bad),
          throwsFormatException,
          reason: 'input: "$bad"',
        );
      }
    });
  });

  group('Link.capture', () {
    test('M1-AC19: trims the url and sets the normalized url', () {
      final savedAt = DateTime.utc(2026, 12, 7);
      final link = Link.capture(
        url: ' https://Example.com/a?utm_source=x#top ',
        title: 'A',
        savedAt: savedAt,
        source: LinkSource.chromeExtension,
      );
      expect(link.url, 'https://Example.com/a?utm_source=x#top');
      expect(link.normalizedUrl, 'https://example.com/a');
      expect(link.title, 'A');
      expect(link.savedAt, savedAt);
      expect(link.source, LinkSource.chromeExtension);
    });

    test('M1-AC19: rejects a url that cannot be normalized', () {
      expect(
        () => Link.capture(
          url: 'chrome://newtab',
          title: '',
          savedAt: DateTime.utc(2026, 12, 7),
          source: LinkSource.chromeExtension,
        ),
        throwsFormatException,
      );
    });
  });
}
