import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart' show LinkState;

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
        // Not built yet (M11): the store sets the real clocks and position.
        readChangedAt: savedAt,
        archivedChangedAt: savedAt,
        tagsChangedAt: savedAt,
        favoriteChangedAt: savedAt,
        changeSeq: 0,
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

/// Converts a sync [LinkState] to the wire type (M11).
extension LinkStateToData on LinkState {
  LinkStateData toData() => LinkStateData(
    link: link.toData(),
    readChangedAt: readChangedAt,
    archivedChangedAt: archivedChangedAt,
    tagsChangedAt: tagsChangedAt,
    favoriteChangedAt: favoriteChangedAt,
    deletedAt: deletedAt,
  );
}

/// Builds the sync [LinkState] from the wire type (M11).
extension LinkStateDataToState on LinkStateData {
  /// Throws [FormatException] when atode_core rejects the link, or a clock
  /// or `deletedAt` is before the link's `savedAt`.
  LinkState toState() {
    final parsed = link.toLink();
    try {
      return LinkState(
        link: parsed,
        readChangedAt: readChangedAt,
        archivedChangedAt: archivedChangedAt,
        tagsChangedAt: tagsChangedAt,
        favoriteChangedAt: favoriteChangedAt,
        deletedAt: deletedAt,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid link state: ${error.message}');
    }
  }
}
