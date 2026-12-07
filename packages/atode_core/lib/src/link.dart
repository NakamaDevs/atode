import 'normalize_url.dart';

/// Where a link was captured.
enum LinkSource {
  /// Saved from the Chrome extension.
  chromeExtension,

  /// Typed or pasted by the user.
  manual,

  /// Imported from GoodLinks.
  goodLinks,
}

/// A saved link. Instances are immutable.
///
/// [normalizedUrl] is the duplicate key: two links with the same normalized
/// URL are the same saved item. Every time is stored in UTC.
final class Link {
  Link({
    required this.url,
    required this.normalizedUrl,
    required this.title,
    required DateTime savedAt,
    required this.source,
    Iterable<String> tags = const [],
    this.favorite = false,
    DateTime? readAt,
    DateTime? archivedAt,
  }) : savedAt = savedAt.toUtc(),
       readAt = readAt?.toUtc(),
       archivedAt = archivedAt?.toUtc(),
       tags = _cleanTags(tags) {
    if (url.trim().isEmpty) {
      throw ArgumentError.value(url, 'url', 'must not be empty');
    }
    if (normalizedUrl.trim().isEmpty) {
      throw ArgumentError.value(
        normalizedUrl,
        'normalizedUrl',
        'must not be empty',
      );
    }
  }

  /// Captures [url] now: trims it and computes its duplicate key.
  ///
  /// Throws [FormatException] when [url] is not an absolute http or https URL.
  factory Link.capture({
    required String url,
    required String title,
    required DateTime savedAt,
    required LinkSource source,
  }) => Link(
    url: url.trim(),
    normalizedUrl: normalizeUrl(url),
    title: title,
    savedAt: savedAt,
    source: source,
  );

  /// Decodes a link that [toJson] encoded.
  ///
  /// Throws [FormatException] when a field is missing or has the wrong type,
  /// the source is unknown, or a time is not valid.
  factory Link.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError('Link.fromJson');

  /// The URL as the user saved it.
  final String url;

  /// The duplicate key for [url].
  final String normalizedUrl;

  /// The page title at save time. It can be empty.
  final String title;

  /// When the link was first saved, in UTC.
  final DateTime savedAt;

  /// Trimmed, unique, non-empty tags in the order they were given.
  final List<String> tags;

  /// Whether the user marked the link as a favorite.
  final bool favorite;

  /// When the user read the link, in UTC, or null if unread.
  final DateTime? readAt;

  /// When the user archived the link, in UTC, or null if not archived.
  final DateTime? archivedAt;

  /// Where the link was captured.
  final LinkSource source;

  /// Whether the link has been read.
  bool get isRead => readAt != null;

  /// Whether the link has been archived.
  bool get isArchived => archivedAt != null;

  /// Returns a copy with the given fields replaced.
  ///
  /// Use [markRead], [markUnread], [archive], and [unarchive] to change
  /// [readAt] and [archivedAt], because those can be cleared.
  Link copyWith({
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    Iterable<String>? tags,
    bool? favorite,
    LinkSource? source,
  }) => Link(
    url: url ?? this.url,
    normalizedUrl: normalizedUrl ?? this.normalizedUrl,
    title: title ?? this.title,
    savedAt: savedAt ?? this.savedAt,
    tags: tags ?? this.tags,
    favorite: favorite ?? this.favorite,
    readAt: readAt,
    archivedAt: archivedAt,
    source: source ?? this.source,
  );

  /// Returns a copy that was read at [at].
  Link markRead(DateTime at) => _withDates(readAt: at, archivedAt: archivedAt);

  /// Returns an unread copy.
  Link markUnread() => _withDates(readAt: null, archivedAt: archivedAt);

  /// Returns a copy that was archived at [at].
  Link archive(DateTime at) => _withDates(readAt: readAt, archivedAt: at);

  /// Returns a copy that is not archived.
  Link unarchive() => _withDates(readAt: readAt, archivedAt: null);

  Link _withDates({required DateTime? readAt, required DateTime? archivedAt}) =>
      Link(
        url: url,
        normalizedUrl: normalizedUrl,
        title: title,
        savedAt: savedAt,
        tags: tags,
        favorite: favorite,
        readAt: readAt,
        archivedAt: archivedAt,
        source: source,
      );

  /// Encodes this link as JSON-compatible values.
  Map<String, Object?> toJson() => throw UnimplementedError('Link.toJson');

  @override
  bool operator ==(Object other) =>
      other is Link &&
      other.url == url &&
      other.normalizedUrl == normalizedUrl &&
      other.title == title &&
      other.savedAt == savedAt &&
      _listEquals(other.tags, tags) &&
      other.favorite == favorite &&
      other.readAt == readAt &&
      other.archivedAt == archivedAt &&
      other.source == source;

  @override
  int get hashCode => Object.hash(
    url,
    normalizedUrl,
    title,
    savedAt,
    Object.hashAll(tags),
    favorite,
    readAt,
    archivedAt,
    source,
  );

  @override
  String toString() => 'Link($normalizedUrl, title: $title)';
}

List<String> _cleanTags(Iterable<String> tags) {
  final seen = <String>{};
  final cleaned = <String>[];
  for (final tag in tags) {
    final trimmed = tag.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) {
      cleaned.add(trimmed);
    }
  }
  return List.unmodifiable(cleaned);
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
