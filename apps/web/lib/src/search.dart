import 'package:atode_client/atode_client.dart' show LinkQuery;
import 'package:atode_core/atode_core.dart' show LinkSource, attributesJson;

/// The state choice of the search form (GH-99).
enum SearchState { all, unread, read, archived }

/// The search and the filters of the web app (GH-99). The page address
/// holds them, so a person can share or bookmark a search (GH99-AC9).
final class WebSearch {
  const WebSearch({
    this.text = '',
    this.state = SearchState.all,
    this.tags = const [],
    this.hasHighlights,
    this.hasArticle,
    this.source,
    this.from,
    this.to,
    this.attributePath = '',
    this.attributeValue = '',
  });

  /// The words of the search field.
  final String text;
  final SearchState state;

  /// The link has each of these tags.
  final List<String> tags;

  /// Null takes both.
  final bool? hasHighlights;

  /// Null takes both.
  final bool? hasArticle;

  /// A [LinkSource] name, or null for each source.
  final String? source;

  /// The first saved day, at 00:00 UTC.
  final DateTime? from;

  /// The last saved day, at 00:00 UTC. The range includes this day.
  final DateTime? to;

  /// The path of the attribute filter, for example `goodlinks.fields.author`.
  final String attributePath;

  /// The value of the attribute filter (see [attributesJson]).
  final String attributeValue;

  /// This search with the given fields changed. A nullable field takes a
  /// function, so that it can change to null.
  WebSearch copyWith({
    String? text,
    SearchState? state,
    List<String>? tags,
    bool? Function()? hasHighlights,
    bool? Function()? hasArticle,
    String? Function()? source,
    DateTime? Function()? from,
    DateTime? Function()? to,
    String? attributePath,
    String? attributeValue,
  }) => WebSearch(
    text: text ?? this.text,
    state: state ?? this.state,
    tags: tags ?? this.tags,
    hasHighlights: hasHighlights == null ? this.hasHighlights : hasHighlights(),
    hasArticle: hasArticle == null ? this.hasArticle : hasArticle(),
    source: source == null ? this.source : source(),
    from: from == null ? this.from : from(),
    to: to == null ? this.to : to(),
    attributePath: attributePath ?? this.attributePath,
    attributeValue: attributeValue ?? this.attributeValue,
  );

  /// True when the search has no text and no filter (GH99-AC8).
  bool get isEmpty =>
      text.trim().isEmpty &&
      state == SearchState.all &&
      tags.isEmpty &&
      hasHighlights == null &&
      hasArticle == null &&
      source == null &&
      from == null &&
      to == null &&
      attributePath.trim().isEmpty;

  /// The query of `account.findLinks` (GH99-AC6). Throws [FormatException]
  /// when the attribute path has an empty key (GH99-AC13).
  LinkQuery toLinkQuery() {
    final words = text.trim();
    final last = to;
    return LinkQuery(
      text: words.isEmpty ? null : words,
      archived: switch (state) {
        SearchState.all => null,
        SearchState.unread || SearchState.read => false,
        SearchState.archived => true,
      },
      read: switch (state) {
        SearchState.unread => false,
        SearchState.read => true,
        SearchState.all || SearchState.archived => null,
      },
      tags: tags.isEmpty ? null : tags,
      hasHighlights: hasHighlights,
      hasArticle: hasArticle,
      source: source,
      savedFrom: from,
      savedBefore: last == null
          ? null
          : DateTime.utc(last.year, last.month, last.day + 1),
      attributes: attributesJson(attributePath, attributeValue),
    );
  }

  /// [path] with this search as its query (GH99-AC9). The parameters come
  /// in the order of the spec. An empty search gives [path] alone.
  String address(String path) {
    final pairs = <(String, String)>[
      if (text.trim().isNotEmpty) ('q', text.trim()),
      if (state != SearchState.all) ('state', state.name),
      for (final tag in tags) ('tag', tag),
      if (hasHighlights case final bool value) ('highlights', _flag(value)),
      if (hasArticle case final bool value) ('article', _flag(value)),
      if (source case final String value) ('source', value),
      if (from case final DateTime value) ('from', dayText(value)),
      if (to case final DateTime value) ('to', dayText(value)),
      if (attributePath.trim().isNotEmpty) ...[
        ('attr', attributePath.trim()),
        ('value', attributeValue),
      ],
    ];
    if (pairs.isEmpty) return path;
    final query = [
      for (final (key, value) in pairs)
        '$key=${Uri.encodeQueryComponent(value)}',
    ].join('&');
    return '$path?$query';
  }

  /// The search of the query part of an address, with or without its `?`,
  /// and the names of the parameters that are not valid (GH99-AC10,
  /// AC11). Other parameters, such as `signin`, are not part of a search.
  static ({WebSearch search, List<String> ignored}) parse(String search) {
    final query = search.startsWith('?') ? search.substring(1) : search;
    final values = <String, List<String>>{};
    final ignored = <String>[];
    for (final pair in query.split('&')) {
      if (pair.isEmpty) continue;
      final at = pair.indexOf('=');
      var key = 'parameter';
      try {
        key = Uri.decodeQueryComponent(at < 0 ? pair : pair.substring(0, at));
        final value = at < 0
            ? ''
            : Uri.decodeQueryComponent(pair.substring(at + 1));
        values.putIfAbsent(key, () => []).add(value);
      } on FormatException {
        ignored.add(key);
      } on ArgumentError {
        ignored.add(key);
      }
    }
    String? one(String key) => values[key]?.first;
    T? valid<T>(String key, T? Function(String value) read) {
      final value = one(key);
      if (value == null) return null;
      final result = read(value);
      if (result == null) ignored.add(key);
      return result;
    }

    final state = valid('state', (v) {
      final found = SearchState.values.asNameMap()[v];
      return found == SearchState.all ? null : found;
    });
    final highlights = valid('highlights', _readFlag);
    final article = valid('article', _readFlag);
    final source = valid(
      'source',
      (v) => LinkSource.values.any((s) => s.name == v) ? v : null,
    );
    final from = valid('from', readDay);
    var to = valid('to', readDay);
    if (from != null && to != null && to.isBefore(from)) {
      ignored.add('to');
      to = null;
    }
    return (
      search: WebSearch(
        text: one('q') ?? '',
        state: state ?? SearchState.all,
        tags: [
          for (final tag in values['tag'] ?? const <String>[])
            if (tag.trim().isNotEmpty) tag.trim(),
        ],
        hasHighlights: highlights?.$1,
        hasArticle: article?.$1,
        source: source,
        from: from,
        to: to,
        attributePath: one('attr') ?? '',
        attributeValue: one('value') ?? '',
      ),
      ignored: ignored,
    );
  }

  static String _flag(bool value) => value ? 'yes' : 'no';

  /// A flag in a record, so that `false` is not the null of "not valid".
  static (bool,)? _readFlag(String value) => switch (value) {
    'yes' => (true,),
    'no' => (false,),
    _ => null,
  };
}

/// [day] as `YYYY-MM-DD`.
String dayText(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// The UTC day of a `YYYY-MM-DD` text, or null when the text is not a real
/// day in that form.
DateTime? readDay(String text) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  if (match == null) return null;
  final day = DateTime.utc(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
  return dayText(day) == text ? day : null;
}
