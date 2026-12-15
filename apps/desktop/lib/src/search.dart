import 'package:atode_client/atode_client.dart' show LinkQuery;
import 'package:atode_cli/atode_cli.dart' show StorageArea;
import 'package:atode_core/atode_core.dart' show attributesJson;

// GH-99: the attribute rule lives in atode_core, for the web app too.
export 'package:atode_core/atode_core.dart' show attributesJson;

/// The tabs of the link list.
enum LinkFilter { unread, read, archived }

/// The search and the filters of the link list (GH-97). The app keeps the
/// last one in the profile (GH97-AC18).
final class DesktopSearch {
  const DesktopSearch({
    this.text = '',
    this.tab = LinkFilter.unread,
    this.tags = const [],
    this.hasHighlights,
    this.hasArticle,
    this.source,
    this.savedFrom,
    this.savedBefore,
    this.attributePath = '',
    this.attributeValue = '',
  });

  /// The words of the search field.
  final String text;
  final LinkFilter tab;

  /// The link has each of these tags.
  final List<String> tags;

  /// Null takes both.
  final bool? hasHighlights;

  /// Null takes both.
  final bool? hasArticle;

  /// A `LinkSource` name, or null for each source.
  final String? source;
  final DateTime? savedFrom;
  final DateTime? savedBefore;

  /// The path of the attribute filter, for example `goodlinks.fields.author`.
  final String attributePath;

  /// The value of the attribute filter. See [attributesJson].
  final String attributeValue;

  /// Whether a filter other than the tab is set.
  bool get hasFilters =>
      tags.isNotEmpty ||
      hasHighlights != null ||
      hasArticle != null ||
      source != null ||
      savedFrom != null ||
      savedBefore != null ||
      attributePath.trim().isNotEmpty;

  /// Whether the list asks the server: a search or a filter is set.
  bool get usesServer => text.trim().isNotEmpty || hasFilters;

  /// The query of `link.find`. Throws [FormatException] when the attribute
  /// path is not valid.
  LinkQuery toLinkQuery() => LinkQuery(
    text: text.trim().isEmpty ? null : text.trim(),
    archived: tab == LinkFilter.archived,
    read: switch (tab) {
      LinkFilter.unread => false,
      LinkFilter.read => true,
      LinkFilter.archived => null,
    },
    tags: tags.isEmpty ? null : tags,
    hasHighlights: hasHighlights,
    hasArticle: hasArticle,
    source: source,
    savedFrom: savedFrom,
    savedBefore: savedBefore,
    attributes: attributesJson(attributePath, attributeValue),
  );

  DesktopSearch copyWith({
    String? text,
    LinkFilter? tab,
    List<String>? tags,
    bool? Function()? hasHighlights,
    bool? Function()? hasArticle,
    String? Function()? source,
    DateTime? savedFrom,
    DateTime? Function()? savedFromOrNull,
    DateTime? savedBefore,
    DateTime? Function()? savedBeforeOrNull,
    String? attributePath,
    String? attributeValue,
  }) => DesktopSearch(
    text: text ?? this.text,
    tab: tab ?? this.tab,
    tags: tags ?? this.tags,
    hasHighlights: hasHighlights == null ? this.hasHighlights : hasHighlights(),
    hasArticle: hasArticle == null ? this.hasArticle : hasArticle(),
    source: source == null ? this.source : source(),
    savedFrom:
        savedFrom ??
        (savedFromOrNull == null ? this.savedFrom : savedFromOrNull()),
    savedBefore:
        savedBefore ??
        (savedBeforeOrNull == null ? this.savedBefore : savedBeforeOrNull()),
    attributePath: attributePath ?? this.attributePath,
    attributeValue: attributeValue ?? this.attributeValue,
  );

  /// The same search with no filter but the tab.
  DesktopSearch withoutFilters() => DesktopSearch(text: text, tab: tab);

  Map<String, Object?> toJson() => {
    'text': text,
    'tab': tab.name,
    'tags': tags,
    'hasHighlights': ?hasHighlights,
    'hasArticle': ?hasArticle,
    'source': ?source,
    'savedFrom': ?savedFrom?.toUtc().toIso8601String(),
    'savedBefore': ?savedBefore?.toUtc().toIso8601String(),
    'attributePath': attributePath,
    'attributeValue': attributeValue,
  };

  /// The search of [json], or the default for a value that is not one.
  factory DesktopSearch.fromJson(Object? json) {
    if (json is! Map) return const DesktopSearch();
    T? typed<T>(String key) => json[key] is T ? json[key] as T : null;
    DateTime? time(String key) =>
        DateTime.tryParse(typed<String>(key) ?? '')?.toUtc();
    return DesktopSearch(
      text: typed<String>('text') ?? '',
      tab:
          LinkFilter.values.asNameMap()[typed<String>('tab')] ??
          LinkFilter.unread,
      tags: [
        for (final tag in typed<List<Object?>>('tags') ?? const [])
          if (tag is String) tag,
      ],
      hasHighlights: typed<bool>('hasHighlights'),
      hasArticle: typed<bool>('hasArticle'),
      source: typed<String>('source'),
      savedFrom: time('savedFrom'),
      savedBefore: time('savedBefore'),
      attributePath: typed<String>('attributePath') ?? '',
      attributeValue: typed<String>('attributeValue') ?? '',
    );
  }
}

/// Keeps the last [DesktopSearch] in the profile (GH97-AC18).
final class DesktopSearchStore {
  DesktopSearchStore(this.area);

  static const storageKey = 'atode.desktop.search.v1';

  final StorageArea area;

  Future<DesktopSearch> read() async =>
      DesktopSearch.fromJson(await area.get(storageKey));

  Future<void> write(DesktopSearch search) =>
      area.set(storageKey, search.toJson());
}
