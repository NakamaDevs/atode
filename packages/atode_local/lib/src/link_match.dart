import 'package:atode_core/atode_core.dart';

/// What a search needs a link to have (GH-95).
///
/// It asks only for texts that a store can read with no decode of the full
/// link: the title, the URL, and the normalized URL.
sealed class LinkMatch {
  const LinkMatch();

  /// Whether [link] has it.
  bool has(Link link);
}

/// Every word of [words] is in the title or in the URL, with any case.
final class WordsMatch extends LinkMatch {
  /// The [words] are lowercase, and have no space.
  const WordsMatch(this.words);

  /// The words of [query], which a person typed.
  factory WordsMatch.of(String query) => WordsMatch([
    for (final word in query.toLowerCase().split(RegExp(r'\s+')))
      if (word.isNotEmpty) word,
  ]);

  final List<String> words;

  @override
  bool has(Link link) {
    final title = link.title.toLowerCase();
    final url = link.url.toLowerCase();
    return words.every((word) => title.contains(word) || url.contains(word));
  }
}

/// The normalized URL passes [test].
final class UrlMatch extends LinkMatch {
  const UrlMatch(this.test);

  final bool Function(String normalizedUrl) test;

  @override
  bool has(Link link) => test(link.normalizedUrl);
}
