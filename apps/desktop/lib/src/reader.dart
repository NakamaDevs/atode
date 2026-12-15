import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_cli/atode_cli.dart'
    show ArticleRead, AtodeService, StorageArea;

/// The words a minute of the reading time (GH-73).
const wordsPerMinute = 230;

/// The reading time of [words], rounded up, at least 1 minute.
int readingMinutes(int words) => _minutesOf(words);

int _minutesOf(int words) => max(1, (words / wordsPerMinute).ceil());

/// The words of [text], split at white space.
int countWords(String text) =>
    text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;

/// One match of a search in the reader: the segment and its range.
final class TextMatch {
  const TextMatch(this.segment, this.start, this.end);

  final int segment;
  final int start;
  final int end;
}

/// Each match of [query] in [segments], with any case, in order
/// (GH73-AC13). A blank query finds nothing.
List<TextMatch> findMatches(List<String> segments, String query) {
  final words = query.trim();
  if (words.isEmpty) return const [];
  final pattern = RegExp(RegExp.escape(words), caseSensitive: false);
  return [
    for (var i = 0; i < segments.length; i++)
      for (final match in pattern.allMatches(segments[i]))
        TextMatch(i, match.start, match.end),
  ];
}

/// One GoodLinks highlight, with its note.
final class ReaderHighlight {
  const ReaderHighlight(
    this.content, {
    this.note,
    this.createdAt,
    this.id,
    this.fromGoodLinks = true,
  });

  final String content;
  final String? note;

  /// The time in seconds since the epoch, for the order.
  final num? createdAt;

  /// The id of a highlight that the person made, or null for a GoodLinks
  /// highlight, which the app never changes.
  final String? id;

  /// Whether the highlight comes from the GoodLinks import.
  final bool fromGoodLinks;
}

/// The kind of one block of the article text.
enum BlockKind { heading1, heading2, heading3, paragraph, quote, listItem }

/// One block of the article text, as plain text.
final class ArticleBlock {
  const ArticleBlock(this.kind, this.text);

  final BlockKind kind;
  final String text;
}

final _heading = RegExp(r'^(#{1,3})\s+(.*)$');
final _listItem = RegExp(r'^(?:[-*+]|\d+[.)])\s+(.*)$');

/// The blocks of the Markdown [text] (GH73-AC4). It knows headings,
/// paragraphs, block quotes, and list items. Other marks stay as text.
List<ArticleBlock> articleBlocks(String text) {
  final blocks = <ArticleBlock>[];
  final lines = <String>[];
  var kind = BlockKind.paragraph;

  void flush() {
    if (lines.isEmpty) return;
    blocks.add(ArticleBlock(kind, lines.join(' ')));
    lines.clear();
    kind = BlockKind.paragraph;
  }

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      flush();
      continue;
    }
    if (_heading.firstMatch(line) case final match?) {
      flush();
      final level = match.group(1)!.length;
      blocks.add(
        ArticleBlock(
          [BlockKind.heading1, BlockKind.heading2, BlockKind.heading3][level -
              1],
          match.group(2)!.trim(),
        ),
      );
      continue;
    }
    if (_listItem.firstMatch(line) case final match?) {
      flush();
      blocks.add(ArticleBlock(BlockKind.listItem, match.group(1)!.trim()));
      continue;
    }
    if (line.startsWith('>')) {
      if (kind != BlockKind.quote) flush();
      kind = BlockKind.quote;
      lines.add(line.substring(1).trim());
      continue;
    }
    if (kind == BlockKind.quote) flush();
    lines.add(line);
  }
  flush();
  return blocks;
}

/// What the reader shows for one link (GH73-AC1 to AC4). A value of the
/// wrong type is left out.
final class ReaderContent {
  ReaderContent._({
    required this.link,
    required this.summary,
    required this.author,
    required this.wordCount,
    required this.highlights,
    required this.blocks,
    required this.hasArticle,
    required this.note,
  });

  /// Reads [link] and its GoodLinks data, and the Markdown [article] text
  /// when there is one.
  factory ReaderContent.fromLink(Link link, {String? article}) {
    final goodLinks = link.customAttributes['goodlinks'];
    final namespace = goodLinks is Map ? goodLinks : const <Object?, Object?>{};
    final rawFields = namespace['fields'];
    final fields = rawFields is Map ? rawFields : const <Object?, Object?>{};
    final rawHighlights = namespace['highlights'];
    final blocks = article == null
        ? const <ArticleBlock>[]
        : articleBlocks(article);
    final field = fields['wordCount'];
    final words = field is int && field > 0
        ? field
        : (article == null ? null : countWords(article));
    return ReaderContent._(
      link: link,
      summary: _text(fields['summary']),
      author: _text(fields['author']),
      wordCount: words == null || words == 0 ? null : words,
      highlights: _highlights(rawHighlights, atodeValueOf(link)['highlights']),
      blocks: blocks,
      hasArticle: article != null && blocks.isNotEmpty,
      note: _text(atodeValueOf(link)['note']),
    );
  }

  final Link link;
  final String? summary;
  final String? author;
  final int? wordCount;
  final List<ReaderHighlight> highlights;
  final List<ArticleBlock> blocks;

  /// Whether the article text came from the source.
  final bool hasArticle;

  /// The note of the person on the link, from the atode namespace.
  final String? note;

  String get title => link.title.isEmpty ? link.url : link.title;

  /// The texts that the search reads, in the order of the reader: the
  /// title, the summary, each highlight and its note, and each block.
  List<String> get segments => [
    title,
    ?summary,
    ?note,
    for (final highlight in highlights) ...[highlight.content, ?highlight.note],
    for (final block in blocks) block.text,
  ];

  int? get readingMinutes {
    final words = wordCount;
    return words == null ? null : _minutesOf(words);
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  /// The GoodLinks highlights of [goodLinks] and the highlights of the
  /// person in [atode], oldest first (GH73-AC3). Highlights with no time
  /// come last. On equal or missing times, the GoodLinks ones come first,
  /// each list in its order.
  static List<ReaderHighlight> _highlights(Object? goodLinks, Object? atode) {
    final found = <ReaderHighlight>[];
    for (final item in goodLinks is List ? goodLinks : const <Object?>[]) {
      if (item is! Map) continue;
      final content = _text(item['content']);
      if (content == null) continue;
      found.add(
        ReaderHighlight(
          content,
          note: _text(item['note']),
          createdAt: _time(item['createdAt']),
        ),
      );
    }
    for (final item in atode is List ? atode : const <Object?>[]) {
      if (item is! Map) continue;
      final content = _text(item['content']);
      final id = item['id'];
      if (content == null || id is! String || id.isEmpty) continue;
      found.add(
        ReaderHighlight(
          content,
          note: _text(item['note']),
          createdAt: _time(item['createdAt']),
          id: id,
          fromGoodLinks: false,
        ),
      );
    }
    final order = [for (var i = 0; i < found.length; i++) i]
      ..sort((a, b) {
        // A total order: a pair with one missing time must not fall back
        // to the stored order, or the sort leaves timed ones out of order.
        final at = found[a].createdAt;
        final bt = found[b].createdAt;
        if (at == null && bt == null) return a.compareTo(b);
        if (at == null) return 1;
        if (bt == null) return -1;
        final byTime = at.compareTo(bt);
        return byTime != 0 ? byTime : a.compareTo(b);
      });
    return List.unmodifiable([for (final i in order) found[i]]);
  }

  /// A time in seconds since the epoch: a number as GoodLinks gives it,
  /// or ISO 8601 text as the app writes it.
  static num? _time(Object? value) {
    if (value is num) return value;
    if (value is! String) return null;
    final time = DateTime.tryParse(value);
    return time == null
        ? num.tryParse(value)
        : time.millisecondsSinceEpoch / 1000;
  }
}

/// Gives the Markdown article text of a link, or why there is none
/// (GH-73 step 3).
abstract interface class ArticleSource {
  Future<ArticleRead> article(Link link);
}

/// The article text from the server of the profile, with one
/// `article.read` call (GH73-AC25).
final class ServiceArticleSource implements ArticleSource {
  const ServiceArticleSource(this.service);

  final AtodeService service;

  @override
  Future<ArticleRead> article(Link link) =>
      service.readArticle(link.normalizedUrl);
}

enum ReaderFont {
  sans('Sans', 'Inter'),
  serif('Serif', 'Georgia'),
  mono('Mono', 'Menlo');

  const ReaderFont(this.label, this.family);

  final String label;
  final String family;
}

enum ReaderWidth {
  narrow('Narrow', 560),
  medium('Medium', 680),
  wide('Wide', 820);

  const ReaderWidth(this.label, this.pixels);

  final String label;
  final double pixels;
}

enum ReaderTheme {
  app('Like the app'),
  light('Light'),
  dark('Dark');

  const ReaderTheme(this.label);

  final String label;
}

/// The reading settings (GH73-AC7, AC8).
final class ReaderSettings {
  const ReaderSettings({
    this.font = ReaderFont.serif,
    this.size = defaultSize,
    this.width = ReaderWidth.medium,
    this.theme = ReaderTheme.app,
  });

  static const defaultSize = 18;
  static const smallest = 14;
  static const largest = 26;

  /// The settings of [json]. A value that is not valid gives its default.
  factory ReaderSettings.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    T named<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final value in values) {
        if (value.name == name) return value;
      }
      return fallback;
    }

    final size = map['size'];
    return ReaderSettings(
      font: named(ReaderFont.values, map['font'], ReaderFont.serif),
      size: size is int && size >= smallest && size <= largest && size.isEven
          ? size
          : defaultSize,
      width: named(ReaderWidth.values, map['width'], ReaderWidth.medium),
      theme: named(ReaderTheme.values, map['theme'], ReaderTheme.app),
    );
  }

  final ReaderFont font;
  final int size;
  final ReaderWidth width;
  final ReaderTheme theme;

  ReaderSettings copyWith({
    ReaderFont? font,
    int? size,
    ReaderWidth? width,
    ReaderTheme? theme,
  }) => ReaderSettings(
    font: font ?? this.font,
    size: size ?? this.size,
    width: width ?? this.width,
    theme: theme ?? this.theme,
  );

  ReaderSettings larger() => copyWith(size: min(largest, size + 2));

  ReaderSettings smaller() => copyWith(size: max(smallest, size - 2));

  Map<String, Object?> toJson() => {
    'font': font.name,
    'size': size,
    'width': width.name,
    'theme': theme.name,
  };
}

/// Keeps the [ReaderSettings] in the profile.
final class ReaderSettingsStore {
  ReaderSettingsStore(this.area);

  static const storageKey = 'atode.desktop.reader.v1';

  final StorageArea area;

  Future<ReaderSettings> read() async =>
      ReaderSettings.fromJson(await area.get(storageKey));

  Future<void> write(ReaderSettings settings) =>
      area.set(storageKey, settings.toJson());
}
