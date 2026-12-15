import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_cli/atode_cli.dart' show StorageArea, atodeNamespace;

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
  const ReaderHighlight(this.content, {this.note, this.createdAt});

  final String content;
  final String? note;

  /// The GoodLinks time, in seconds or as ISO text, for the order.
  final num? createdAt;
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
/// The most characters of a note, after trim (GH-73 step 4).
const maxNoteLength = 4000;

/// A note with more than [maxNoteLength] characters.
final class NoteTooLong implements Exception {
  const NoteTooLong();
}

/// The [atodeNamespace] value of [link] as the app writes it: without the
/// `source` and the `importedAt` that the server adds.
Map<String, Object?> atodeValueOf(Link link) {
  final raw = link.customAttributes[atodeNamespace];
  if (raw is! Map) return {};
  return {
    for (final entry in raw.entries)
      if (entry.key != 'source' && entry.key != 'importedAt')
        '${entry.key}': entry.value,
  };
}

/// [value] with the note [text], trimmed. An empty note removes the key
/// (GH73-AC15). Throws [NoteTooLong] over [maxNoteLength] characters.
Map<String, Object?> withNote(Map<String, Object?> value, String text) {
  final note = text.trim();
  if (note.length > maxNoteLength) throw const NoteTooLong();
  return {
    for (final entry in value.entries)
      if (entry.key != 'note') entry.key: entry.value,
    if (note.isNotEmpty) 'note': note,
  };
}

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
      highlights: _highlights(rawHighlights),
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

  static List<ReaderHighlight> _highlights(Object? raw) {
    if (raw is! List) return const [];
    final found = <ReaderHighlight>[];
    for (final item in raw) {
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
    final order = [for (var i = 0; i < found.length; i++) i]
      ..sort((a, b) {
        final at = found[a].createdAt;
        final bt = found[b].createdAt;
        if (at == null || bt == null || at == bt) return a.compareTo(b);
        return at.compareTo(bt);
      });
    return List.unmodifiable([for (final i in order) found[i]]);
  }

  static num? _time(Object? value) => switch (value) {
    final num seconds => seconds,
    final String text =>
      DateTime.tryParse(text)?.millisecondsSinceEpoch.toDouble() ??
          num.tryParse(text),
    _ => null,
  };
}

/// Gives the Markdown article text of a link, or null (GH-73). The real
/// source comes after the GH-41 article step is live.
abstract interface class ArticleSource {
  Future<String?> article(Link link);
}

/// The source of step 1: no link has article text yet.
final class NoArticleSource implements ArticleSource {
  const NoArticleSource();

  @override
  Future<String?> article(Link link) async => null;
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
