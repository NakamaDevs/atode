@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_server/src/web/privacy_page.dart';
import 'package:atode_server/src/web/privacy_policy_text.dart';
import 'package:test/test.dart';

const limitedUse =
    'The use of information received from Google APIs will adhere to the '
    'Chrome Web Store User Data Policy, including the Limited Use '
    'requirements.';

void main() {
  group('GH84-AC8: the page is the policy in docs/privacy-policy.md', () {
    test('the server holds the text of the file', () {
      final file = File('../../docs/privacy-policy.md').readAsStringSync();
      expect(
        privacyPolicyMarkdown,
        file,
        reason:
            'Run `dart run tool/write_privacy_policy.dart` in '
            'packages/atode_server after a change to the policy.',
      );
    });

    test('the page holds the Limited Use statement word for word', () {
      final text = privacyPageHtml
          .replaceAll(RegExp('<[^>]+>'), ' ')
          .split(RegExp(r'\s+'))
          .where((word) => word.isNotEmpty)
          .join(' ');
      expect(text, contains(limitedUse));
    });

    test('the page needs no script and has no inline style', () {
      expect(privacyPageHtml, isNot(contains('<script')));
      expect(privacyPageHtml, isNot(contains('style=')));
      expect(privacyPageHtml, isNot(contains('<style')));
      expect(privacyPageHtml, contains('href="/privacy.css"'));
    });

    test('no Markdown is left in the page', () {
      final body = privacyPageHtml.replaceAll(RegExp('<code>[^<]*</code>'), '');
      for (final mark in ['**', '](', '| ', '\n#', '\n- ', '\n> ']) {
        expect(body, isNot(contains(mark)), reason: mark);
      }
    });

    test('the page has a title, the effective date, and no review marks', () {
      expect(privacyPageHtml, startsWith('<!doctype html>'));
      expect(privacyPageHtml, contains('<title>Atode privacy policy</title>'));
      expect(privacyPageHtml, contains('Effective date: December 18, 2026.'));
      for (final mark in ['DRAFT', 'REVIEW', 'Open for review']) {
        expect(privacyPageHtml, isNot(contains(mark)), reason: mark);
      }
    });
  });

  group('renderMarkdown: the parts of Markdown that the policy uses', () {
    test('headings get an id from their text', () {
      expect(
        renderMarkdown('# Title\n\n## Delete your data\n'),
        '<h1 id="title">Title</h1>\n'
        '<h2 id="delete-your-data">Delete your data</h2>\n',
      );
    });

    test('the lines of a paragraph join', () {
      expect(
        renderMarkdown('One\ntwo.\n\nThree.\n'),
        '<p>One two.</p>\n<p>Three.</p>\n',
      );
    });

    test('a list item can go on over more lines', () {
      expect(
        renderMarkdown('- One\n  more.\n- Two\n'),
        '<ul>\n<li>One more.</li>\n<li>Two</li>\n</ul>\n',
      );
    });

    test('a table has a head and a body', () {
      expect(
        renderMarkdown('| A | B |\n|---|---|\n| `x` | y |\n'),
        '<table>\n<thead><tr><th>A</th><th>B</th></tr></thead>\n'
        '<tbody>\n<tr><td><code>x</code></td><td>y</td></tr>\n</tbody>\n'
        '</table>\n',
      );
    });

    test('a quote holds a paragraph', () {
      expect(
        renderMarkdown('> **Note.** One\n> two.\n'),
        '<blockquote><p><strong>Note.</strong> One two.</p></blockquote>\n',
      );
    });

    test('links, code, and bold text', () {
      expect(
        renderMarkdown('See [the backups](#backups), `a<b`, and **c**.\n'),
        '<p>See <a href="#backups">the backups</a>, <code>a&lt;b</code>, '
        'and <strong>c</strong>.</p>\n',
      );
    });

    test('text is escaped', () {
      expect(
        renderMarkdown('A "quote" & <tag>.\n'),
        '<p>A &quot;quote&quot; &amp; &lt;tag&gt;.</p>\n',
      );
    });

    test('a link goes only to a page anchor or to https', () {
      expect(
        renderMarkdown('[x](javascript:alert(1))\n'),
        '<p>[x](javascript:alert(1))</p>\n',
      );
      expect(
        renderMarkdown('[x](https://example.test/a)\n'),
        '<p><a href="https://example.test/a">x</a></p>\n',
      );
    });
  });
}
