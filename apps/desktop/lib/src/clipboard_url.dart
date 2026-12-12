/// The first `http` or `https` URL in [text], or null (GH30-AC9).
///
/// A URL ends at white space. Punctuation at its end, such as the comma of
/// a sentence, is not part of it.
String? urlFromClipboard(String? text) {
  if (text == null) return null;
  final match = _url.firstMatch(text);
  if (match == null) return null;
  final url = match.group(0)!.replaceFirst(RegExp(r'''[.,;:!?)\]}'"]+$'''), '');
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  return url;
}

final _url = RegExp(r'https?://\S+', caseSensitive: false);
