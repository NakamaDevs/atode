/// The folder of the page at [path], with a slash at the end (GH-147).
String baseOf(String path) => path.substring(0, path.lastIndexOf('/') + 1);

/// The page address without the `signin` and `github` query parameters that
/// the server's sign-in callback adds, or null when the address has none
/// (#43, #53).
///
/// The app reads the notice once at start. Then it replaces the address, so
/// a reload or a bookmark does not show an old sign-in result again.
String? withoutSignIn(String path, String search, String hash) {
  final query = search.startsWith('?') ? search.substring(1) : search;
  if (query.isEmpty) return null;
  final pairs = query.split('&');
  // `github` is the result of "Add GitHub sign-in" (GH53-AC16).
  final kept = pairs.where((pair) {
    try {
      final key = Uri.decodeQueryComponent(pair.split('=').first);
      return key != 'signin' && key != 'github';
    } on FormatException {
      return true;
    } on ArgumentError {
      return true;
    }
  });
  if (kept.length == pairs.length) return null;
  final rest = kept.join('&');
  return '$path${rest.isEmpty ? '' : '?$rest'}$hash';
}
