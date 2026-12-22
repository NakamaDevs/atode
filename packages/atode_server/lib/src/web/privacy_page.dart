import 'dart:convert';

import 'package:serverpod/serverpod.dart';

import 'privacy_policy_text.dart';
import 'web_files.dart';

/// The privacy policy at `/privacy` (GH84-AC8).
///
/// The text is `docs/privacy-policy.md`, which
/// `tool/write_privacy_policy.dart` copies into [privacyPolicyMarkdown].
/// The server makes the HTML once, at start. The page needs no sign-in, no
/// script, and no build of the web app. It takes the theme from
/// `/atode.css` when the web app is there, and its own layout from
/// `/privacy.css`.

/// The path of the page.
const privacyPath = '/privacy';

/// The path of the style sheet of the page.
const privacyStylePath = '/privacy.css';

/// Escapes `&`, `<`, `>`, and `"`, and keeps `/`, so a URL stays readable.
const _escape = HtmlEscape(
  HtmlEscapeMode(
    name: 'privacy',
    escapeLtGt: true,
    escapeQuot: true,
    escapeApos: false,
    escapeSlash: false,
  ),
);

/// The page, made from [privacyPolicyMarkdown].
final String privacyPageHtml = _page(privacyPolicyMarkdown);

String _page(String markdown) {
  final title = RegExp(
    r'^# (.+)$',
    multiLine: true,
  ).firstMatch(markdown)?.group(1);
  return '<!doctype html>\n'
      '<html lang="en"><head><meta charset="utf-8">'
      '<meta name="viewport" content="width=device-width, initial-scale=1">'
      '<title>${_escape.convert(title ?? 'Privacy policy')}</title>'
      '<link rel="stylesheet" href="/atode.css">'
      '<link rel="stylesheet" href="$privacyStylePath">'
      '</head><body><main>\n'
      '${renderMarkdown(markdown)}'
      '</main></body></html>\n';
}

/// The style sheet of the page, at [privacyStylePath].
const privacyStyle = '''
:root { color-scheme: light dark; }
body { margin: 0; padding: 2rem 1rem; line-height: 1.5; }
main { max-width: 46rem; margin: 0 auto; }
h1 { margin-top: 0; }
h2 { margin-top: 2rem; }
table { border-collapse: collapse; width: 100%; margin: 1rem 0; }
th, td {
  border: 1px solid var(--border, currentColor); padding: 0.4rem 0.6rem;
  text-align: left; vertical-align: top;
}
blockquote {
  margin: 1rem 0; padding: 0.5rem 1rem;
  border-left: 4px solid var(--border, currentColor);
  background: var(--muted, transparent);
}
code { overflow-wrap: anywhere; }
''';

/// The middleware that answers `GET` and `HEAD` for [privacyPath] and
/// [privacyStylePath] with [webContentSecurityPolicy]. Every other request
/// goes on to the next handler.
Middleware privacyPage() {
  final page = utf8.encode(privacyPageHtml);
  final style = utf8.encode(privacyStyle);
  return (next) => (request) async {
    final method = request.method;
    if (method != Method.get && method != Method.head) return next(request);
    final (bytes, type) = switch (request.url.path) {
      privacyPath => (page, MimeType.html),
      privacyStylePath => (style, MimeType.css),
      _ => (null, null),
    };
    if (bytes == null || type == null) return next(request);
    return Response.ok(
      body: Body.fromData(bytes, mimeType: type),
      headers: Headers.build((h) {
        h['cache-control'] = ['no-cache'];
        h['content-security-policy'] = [webContentSecurityPolicy];
        h['x-content-type-options'] = ['nosniff'];
        h['referrer-policy'] = ['same-origin'];
      }),
    );
  };
}

/// [markdown] as HTML.
///
/// It reads only the parts of Markdown that the policy uses: headings,
/// paragraphs, `-` lists, tables, `>` quotes, and in the text `code`,
/// `**bold**`, and links to a page anchor or to `https`. Each other
/// character is text, and is escaped.
String renderMarkdown(String markdown) {
  final out = StringBuffer();
  final lines = markdown.split('\n');
  var i = 0;
  bool blank(int at) => at >= lines.length || lines[at].trim().isEmpty;
  bool starts(int at) {
    final line = lines[at];
    return line.startsWith('#') ||
        line.startsWith('- ') ||
        line.startsWith('|') ||
        line.startsWith('>');
  }

  while (i < lines.length) {
    final line = lines[i];
    if (line.trim().isEmpty) {
      i++;
    } else if (RegExp(r'^#{1,6} ').hasMatch(line)) {
      final level = line.indexOf(' ');
      final text = line.substring(level + 1).trim();
      out.writeln('<h$level id="${_anchor(text)}">${_inline(text)}</h$level>');
      i++;
    } else if (line.startsWith('- ')) {
      out.writeln('<ul>');
      while (i < lines.length && lines[i].startsWith('- ')) {
        final item = [lines[i].substring(2).trim()];
        i++;
        while (!blank(i) && lines[i].startsWith('  ')) {
          item.add(lines[i].trim());
          i++;
        }
        out.writeln('<li>${_inline(item.join(' '))}</li>');
      }
      out.writeln('</ul>');
    } else if (line.startsWith('|')) {
      final rows = <List<String>>[];
      while (i < lines.length && lines[i].startsWith('|')) {
        rows.add(_cells(lines[i]));
        i++;
      }
      out.writeln('<table>');
      final hasHead =
          rows.length > 1 &&
          rows[1].every((cell) => RegExp(r'^:?-+:?$').hasMatch(cell));
      if (hasHead) {
        out.writeln('<thead>${_row(rows.first, 'th')}</thead>');
        rows.removeRange(0, 2);
      }
      out.writeln('<tbody>');
      for (final row in rows) {
        out.writeln(_row(row, 'td'));
      }
      out
        ..writeln('</tbody>')
        ..writeln('</table>');
    } else if (line.startsWith('>')) {
      final quote = <String>[];
      while (i < lines.length && lines[i].startsWith('>')) {
        quote.add(lines[i].substring(1).trim());
        i++;
      }
      out.writeln(
        '<blockquote><p>${_inline(quote.join(' '))}</p></blockquote>',
      );
    } else {
      final text = <String>[];
      while (!blank(i) && (text.isEmpty || !starts(i))) {
        text.add(lines[i].trim());
        i++;
      }
      out.writeln('<p>${_inline(text.join(' '))}</p>');
    }
  }
  return out.toString();
}

List<String> _cells(String line) {
  var text = line.trim();
  if (text.startsWith('|')) text = text.substring(1);
  if (text.endsWith('|')) text = text.substring(0, text.length - 1);
  return [for (final cell in text.split('|')) cell.trim()];
}

String _row(List<String> cells, String tag) =>
    '<tr>${[for (final cell in cells) '<$tag>${_inline(cell)}</$tag>'].join()}</tr>';

String _anchor(String heading) => heading
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

final _inlinePattern = RegExp(
  r'`([^`]+)`|\*\*(.+?)\*\*|\[([^\]]+)\]\((#[a-z0-9-]+|https://[^\s()]+)\)',
);

String _inline(String text) {
  final out = StringBuffer();
  var at = 0;
  for (final match in _inlinePattern.allMatches(text)) {
    out.write(_escape.convert(text.substring(at, match.start)));
    if (match.group(1) case final code?) {
      out.write('<code>${_escape.convert(code)}</code>');
    } else if (match.group(2) case final bold?) {
      out.write('<strong>${_inline(bold)}</strong>');
    } else {
      final href = _escape.convert(match.group(4)!);
      out.write('<a href="$href">${_inline(match.group(3)!)}</a>');
    }
    at = match.end;
  }
  out.write(_escape.convert(text.substring(at)));
  return out.toString();
}
