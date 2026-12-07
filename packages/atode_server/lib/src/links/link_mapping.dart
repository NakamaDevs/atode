import 'package:atode_core/atode_core.dart';

import 'package:serverpod/serverpod.dart' show UuidValue;

import '../generated/protocol.dart';

/// Converts between the core [Link] and the server's wire and row types.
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

  /// A new table row for this link in the list of [accountId], saved by
  /// [clientId].
  LinkRow toRow({required UuidValue accountId, required UuidValue clientId}) =>
      LinkRow(
        url: url,
        normalizedUrl: normalizedUrl,
        title: title,
        savedAt: savedAt,
        tags: tags.toList(),
        favorite: favorite,
        readAt: readAt,
        archivedAt: archivedAt,
        source: source.name,
        accountId: accountId,
        clientId: clientId,
      );
}

/// Builds the core [Link] from a wire link.
extension LinkDataToLink on LinkData {
  /// Throws [FormatException] when atode_core rejects a field: a url that is
  /// not absolute http or https, or an unknown source.
  Link toLink() => _link(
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
}

/// Builds the core [Link] from a table row.
extension LinkRowToLink on LinkRow {
  /// Throws [FormatException] when a stored row is not a valid link.
  Link toLink() => _link(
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
}

Link _link({
  required String url,
  required String normalizedUrl,
  required String title,
  required DateTime savedAt,
  required List<String> tags,
  required bool favorite,
  required DateTime? readAt,
  required DateTime? archivedAt,
  required String source,
}) {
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
