// A copy of apps/web/lib/src/address.dart: the two apps share no package.
/// The page address without the `signin` query parameter that the server's
/// sign-in callback adds, or null when the address has none (#43).
///
/// The app reads the notice once at start. Then it replaces the address, so
/// a reload or a bookmark does not show an old sign-in result again.
String? withoutSignIn(String path, String search, String hash) {
  final query = search.startsWith('?') ? search.substring(1) : search;
  if (query.isEmpty) return null;
  final pairs = query.split('&');
  final kept = pairs.where((pair) => pair.split('=').first != 'signin');
  if (kept.length == pairs.length) return null;
  final rest = kept.join('&');
  return '$path${rest.isEmpty ? '' : '?$rest'}$hash';
}
