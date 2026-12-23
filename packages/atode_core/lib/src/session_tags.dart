import 'link.dart';

/// The start of the tag of a session (GH-109 decision 1).
const sessionPrefix = 'session:';

/// The most characters of a session name, as on the server.
const maxSessionName = 100;

/// Whether [tag] is the tag of a session: the prefix and a name.
bool isSessionTag(String tag) =>
    tag.length > sessionPrefix.length && tag.startsWith(sessionPrefix);

/// The name of the session [tag].
String sessionNameOf(String tag) => tag.substring(sessionPrefix.length);

/// The tag of the last session of [link], or null when it has none. The
/// extension adds a new tag at the end, so the last one is the newest.
String? sessionTagOf(Link link) => link.tags.where(isSessionTag).lastOrNull;

/// The tag of a session that a person names [name], by the rules of the
/// server (GH109-AC20).
///
/// Throws [FormatException] with a message for the person when the name is
/// not valid.
String sessionTagFor(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed.length > maxSessionName) {
    throw const FormatException(
      'A name needs 1 to $maxSessionName characters.',
    );
  }
  return '$sessionPrefix$trimmed';
}

/// [link] with [to] in the place of the tag [from], or with no [from] when
/// [to] is null. The other tags stay.
Link replaceTag(Link link, String from, String? to) => link.copyWith(
  tags: [
    for (final tag in link.tags)
      if (tag != from) tag else ?to,
  ],
);

/// A session: the links that have one session tag.
final class SavedSession {
  const SavedSession({
    required this.tag,
    required this.links,
    required this.savedAt,
  });

  final String tag;

  /// The number of its links, archived links too.
  final int links;

  /// The time of its newest link.
  final DateTime savedAt;

  String get name => sessionNameOf(tag);
}

/// The sessions of [links], newest first, as the server lists them
/// (GH109-AC19). Equal times are in the order of the tags.
List<SavedSession> sessionsOf(Iterable<Link> links) {
  final found = <String, ({int links, DateTime savedAt})>{};
  for (final link in links) {
    for (final tag in link.tags.where(isSessionTag)) {
      final known = found[tag];
      found[tag] = (
        links: (known?.links ?? 0) + 1,
        savedAt: known == null || link.savedAt.isAfter(known.savedAt)
            ? link.savedAt
            : known.savedAt,
      );
    }
  }
  return [
    for (final MapEntry(key: tag, value: session) in found.entries)
      SavedSession(tag: tag, links: session.links, savedAt: session.savedAt),
  ]..sort((a, b) {
    final byTime = b.savedAt.compareTo(a.savedAt);
    return byTime != 0 ? byTime : a.tag.compareTo(b.tag);
  });
}
