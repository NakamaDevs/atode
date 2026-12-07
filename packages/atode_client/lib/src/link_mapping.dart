import 'package:atode_core/atode_core.dart';

import 'protocol/protocol.dart';

/// Converts a core [Link] to the wire type.
extension LinkToData on Link {
  /// This link as it travels on the wire.
  LinkData toData() => LinkData(
    url: url,
    normalizedUrl: normalizedUrl,
    title: title,
    savedAt: savedAt,
    tags: tags.toList(),
    favorite: favorite,
    readAt: readAt,
    archivedAt: archivedAt,
    source: source.name,
  );
}

/// Converts a wire link to the core [Link].
extension LinkDataToLink on LinkData {
  /// Throws [FormatException] when atode_core rejects a field: a url that is
  /// not absolute http or https, or an unknown source.
  Link toLink() {
    final linkSource = LinkSource.values.asNameMap()[source];
    if (linkSource == null) {
      throw FormatException('Unknown link source.', source);
    }
    try {
      return Link(
        url: url,
        normalizedUrl: normalizedUrl,
        title: title,
        savedAt: savedAt,
        tags: tags,
        favorite: favorite,
        readAt: readAt,
        archivedAt: archivedAt,
        source: linkSource,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid link: ${error.message}');
    }
  }
}
