import 'custom_attributes.dart';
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
    Map<String, Object?> customAttributes = const {},
  }) : savedAt = savedAt.toUtc(),
       readAt = readAt?.toUtc(),
       archivedAt = archivedAt?.toUtc(),
       tags = _cleanTags(tags),
       customAttributes = identical(customAttributes, _noAttributes)
           ? _noAttributes
           : checkCustomAttributes(customAttributes) {
    _requireHttpUrl(url, 'url');
    _requireHttpUrl(normalizedUrl, 'normalizedUrl');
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
  /// the source is unknown, or a time is not valid. A JSON object with no
  /// `customAttributes` (written before GH-41) reads as `{}`.
  factory Link.fromJson(Map<String, Object?> json) {
    final tags = _field<List<Object?>>(json, 'tags');
    final attributes = json['customAttributes'];
    if (attributes != null && attributes is! Map) {
      throw const FormatException(
        'Field "customAttributes" has the wrong type.',
      );
    }
    final sourceName = _field<String>(json, 'source');
    final source = LinkSource.values.asNameMap()[sourceName];
    if (source == null) {
      throw FormatException('Unknown link source.', sourceName);
    }
    try {
      return Link(
        url: _field<String>(json, 'url'),
        normalizedUrl: _field<String>(json, 'normalizedUrl'),
        title: _field<String>(json, 'title'),
        savedAt: _time(_field<String>(json, 'savedAt'))!,
        tags: [
          for (final tag in tags)
            tag is String
                ? tag
                : throw FormatException('Every tag must be a string.', tag),
        ],
        favorite: _field<bool>(json, 'favorite'),
        readAt: _time(_field<String?>(json, 'readAt')),
        archivedAt: _time(_field<String?>(json, 'archivedAt')),
        source: source,
        customAttributes: attributes == null
            ? const {}
            : checkCustomAttributes(attributes as Map),
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid link: ${error.message}');
    }
  }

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

  /// Data of sources and features that have no column of their own, by
  /// namespace (GH-41). Unmodifiable, in canonical key order, and valid
  /// by the rules of `checkCustomAttributes`.
  final Map<String, Object?> customAttributes;

  /// The canonical JSON text of [customAttributes].
  String get customAttributesJson =>
      _attributesJson ??= canonicalCustomAttributes(customAttributes);
  String? _attributesJson;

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
    Map<String, Object?>? customAttributes,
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
    customAttributes: customAttributes ?? this.customAttributes,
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
        customAttributes: customAttributes,
      );

  /// Encodes this link as JSON-compatible values.
  Map<String, Object?> toJson() => {
    'url': url,
    'normalizedUrl': normalizedUrl,
    'title': title,
    'savedAt': savedAt.toIso8601String(),
    'tags': tags,
    'favorite': favorite,
    'readAt': readAt?.toIso8601String(),
    'archivedAt': archivedAt?.toIso8601String(),
    'source': source.name,
    // Left out when empty, so a link with none keeps the JSON of before
    // GH-41 (GH41-AC1).
    if (customAttributes.isNotEmpty) 'customAttributes': customAttributes,
  };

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
      other.source == source &&
      other.customAttributesJson == customAttributesJson;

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
    customAttributesJson,
  );

  @override
  String toString() => 'Link($normalizedUrl, title: $title)';
}

const Map<String, Object?> _noAttributes = {};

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

/// Throws [ArgumentError] unless [value] is an absolute http or https URL.
///
/// This keeps `javascript:`, `data:`, and `file:` URLs out of stored links,
/// whatever path builds them. It does not check that a normalized url equals
/// `normalizeUrl(url)`, so a later change to the rules keeps old links valid.
void _requireHttpUrl(String value, String name) {
  try {
    normalizeUrl(value);
  } on FormatException catch (error) {
    throw ArgumentError.value(value, name, error.message);
  }
}

/// Reads the required [key] from [json] as a [T].
///
/// A nullable [T] accepts null, but the key must still be present.
T _field<T>(Map<String, Object?> json, String key) {
  if (!json.containsKey(key)) {
    throw FormatException('Missing field "$key".');
  }
  final value = json[key];
  if (value is T) return value;
  throw FormatException('Field "$key" has the wrong type.', value);
}

final _utcTime = RegExp(
  r'^([+-]\d{6}|-?\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.\d{1,6})?Z$',
);

/// Parses a UTC ISO 8601 time as [Link.toJson] writes it.
///
/// Years outside 0000 to 9999 have a sign, as `toIso8601String` writes them:
/// `-0001` down to `-9999`, then six digits (`+010000`, `-010000`). DateTime.parse rolls an out-of-range month
/// or day over into the next one, so the parts are checked after parsing.
DateTime? _time(String? text) {
  if (text == null) return null;
  final match = _utcTime.firstMatch(text);
  final parsed = match == null ? null : DateTime.tryParse(text);
  if (match == null ||
      parsed == null ||
      parsed.year != int.parse(match[1]!) ||
      parsed.month != int.parse(match[2]!) ||
      parsed.day != int.parse(match[3]!) ||
      parsed.hour != int.parse(match[4]!) ||
      parsed.minute != int.parse(match[5]!) ||
      parsed.second != int.parse(match[6]!)) {
    throw FormatException('Not a UTC ISO 8601 time.', text);
  }
  return parsed;
}
