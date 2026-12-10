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
  refused('refused');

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
