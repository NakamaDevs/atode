import 'dart:convert';

import 'package:atode_client/atode_client.dart' show LinkDataToLink, LinkToData;
import 'package:atode_core/atode_core.dart';

import 'goodlinks_cli.dart';

/// Why the import does not send a link (GH39-AC14, GH39-AC22).
enum SkipReason {
  /// The URL is not http or https.
  notHttp('not-http'),

  /// atode_core refuses the link for another reason.
  invalid('invalid'),

  /// The server refused the link.
  refused('refused'),

  /// The link was sent, but its GoodLinks namespace was larger than the
  /// limit of `customAttributes` (GH41-AC2). The link fields are stored.
  attributesTooLarge('attributes-too-large'),

  /// The link was sent, but the server refused its namespace value.
  attributesRefused('attributes-refused'),

  /// The cached article text is over 1 MiB of UTF-8 (GH-41 Decision 12).
  /// The link and its namespace are stored.
  articleTooLarge('article-too-large'),

  /// GoodLinks gave no answer for the cached article text of the link on
  /// every try (GH41-AC49). The link and its namespace are stored.
  articleUnavailable('article-unavailable'),

  /// The server refused the article text of the link.
  articleRefused('article-refused');

  const SkipReason(this.label);

  /// The name in the summary.
  final String label;
}

/// What the mapper made of one GoodLinks link.
sealed class MapOutcome {
  const MapOutcome();
}

/// A link to send.
final class Mapped extends MapOutcome {
  const Mapped(this.link, {required this.suspectDate});

  final Link link;

  /// Whether the saved time is before the year 2000 (GH39-AC15).
  final bool suspectDate;
}

/// A link that the import does not send.
final class Skipped extends MapOutcome {
  const Skipped(this.reason);

  final SkipReason reason;
}

final _year2000 = DateTime.utc(2000);

/// Makes an Atode link of one GoodLinks link (GH39-AC13). This function is
/// the only code that knows the fields, so a new field (#41) is one line
/// here.
///
/// | GoodLinks | Atode |
/// |---|---|
/// | `url` | `url`, and `normalizedUrl` |
/// | `title`, or absent | `title`, or `""` |
/// | `addedAt` | `savedAt` |
/// | `readAt`, or absent | `readAt`, or null |
/// | `starred` | `favorite` |
/// | `tags`, or absent | `tags`, or none |
/// | (none) | `archivedAt` is null, `source` is `goodLinks` |
MapOutcome mapGoodLinksLink(GoodLinksLink source) {
  final scheme = Uri.tryParse(source.url.trim())?.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') {
    return const Skipped(SkipReason.notHttp);
  }
  try {
    final link = Link(
      url: source.url.trim(),
      normalizedUrl: normalizeUrl(source.url),
      title: source.title ?? '',
      savedAt: source.addedAt,
      source: LinkSource.goodLinks,
      tags: source.tags ?? const [],
      favorite: source.starred,
      readAt: source.readAt,
    );
    // The server reads the link back from its wire form. The same step
    // here finds a link that the server would refuse, before the call.
    link.toData().toLink();
    return Mapped(link, suspectDate: link.savedAt.isBefore(_year2000));
  } on ArgumentError {
    return const Skipped(SkipReason.invalid);
  } on FormatException {
    return const Skipped(SkipReason.invalid);
  }
}

/// The namespace of GoodLinks data in `customAttributes` (GH-41).
const goodLinksNamespace = 'goodlinks';

/// The value of the [goodLinksNamespace] for [source] (GH41-AC21):
/// `fields` is every key of the link as GoodLinks gave it, and
/// `highlights` is every highlight of the link, sorted by `id`. The server
/// adds `source` and `importedAt`.
Map<String, Object?> goodLinksAttributes(
  GoodLinksLink source,
  List<GoodLinksHighlight> highlights,
) {
  final sorted = [...highlights]..sort((a, b) => a.id.compareTo(b.id));
  return {
    'fields': source.raw,
    'highlights': [for (final highlight in sorted) highlight.raw],
  };
}

/// Whether [value] fits as the namespace [namespace] of an otherwise empty
/// `customAttributes`, with room for the `source` and `importedAt` that the
/// server adds (GH41-AC2).
bool fitsNamespace(String namespace, Map<String, Object?> value) =>
    namespaceBytes(namespace, value) != null;

/// The UTF-8 bytes of [value] as the namespace [namespace], in canonical
/// form, or null when it does not fit (see [fitsNamespace]).
int? namespaceBytes(String namespace, Map<String, Object?> value) {
  try {
    checkCustomAttributes({
      namespace: {
        ...value,
        'source': namespace,
        'importedAt': '2026-12-14T00:00:00.000000Z',
      },
    });
    return utf8.encode(encodeCustomAttributes({namespace: value})).length;
  } on ArgumentError {
    return null;
  }
}
