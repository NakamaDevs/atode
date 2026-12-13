import 'pigeon/share_api.g.dart';

final _url = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

/// Punctuation that ends a sentence, not a URL.
const _punctuation = '.,;:!?\'"';

/// Closing brackets, by their opening bracket.
const _brackets = {')': '(', ']': '[', '}': '{'};

/// Removes the punctuation and the closing brackets at the end of [url]
/// that are not part of it. A closing bracket stays when the URL opens it,
/// as in `https://en.wikipedia.org/wiki/Python_(programming_language)`.
String _trimEnd(String url) {
  var end = url.length;
  while (end > 0) {
    final last = url[end - 1];
    if (_punctuation.contains(last)) {
      end--;
      continue;
    }
    final open = _brackets[last];
    if (open == null) break;
    final head = url.substring(0, end);
    final opened = open.allMatches(head).length;
    final closed = last.allMatches(head).length;
    if (closed <= opened) break;
    end--;
  }
  return url.substring(0, end);
}

/// The URL and the title of a share (V2-AC7), or null when the share has no
/// `http` or `https` URL.
///
/// The URL is the item's own URL when it has one, else the first URL in the
/// text. The title is the subject, else the text around the URL.
({String url, String title})? linkFromShare(SharedItem item) {
  final text = item.text ?? '';
  final own = item.url?.trim();
  final String url;
  if (own != null && _url.matchAsPrefix(own) != null) {
    url = own;
  } else {
    final match = _url.firstMatch(text);
    if (match == null) return null;
    url = _trimEnd(match.group(0)!);
  }
  final subject = item.subject?.trim() ?? '';
  final title = subject.isNotEmpty
      ? subject
      : text.replaceAll(url, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return (url: url, title: _cleanTitle(title));
}

/// Drops the brackets and punctuation that the URL left at the edges.
String _cleanTitle(String title) => title
    .replaceAll(RegExp(r'^[\s(\[{:,;-]+'), '')
    .replaceAll(RegExp(r'[\s(\[{:,;-]+$'), '')
    .replaceAll(RegExp(r'^[).\]}]+$'), '')
    .trim();
