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
    customAttributes: customAttributesJson,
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
    customAttributes: customAttributes,
  );
}

/// A `link` row with the text of its `customAttributes` column, which the
/// generated [LinkRow] does not have (GH-41 spec, Decision 5).
final class StoredLink {
  const StoredLink(this.row, this.customAttributes);

  final LinkRow row;

  /// The `jsonb` value as Postgres writes it: valid JSON, but not in the
  /// canonical form.
  final String customAttributes;

  /// Throws [FormatException] when a stored row is not a valid state.
  LinkState toState() {
    try {
      return LinkState(
        link: toLink(),
        readChangedAt: row.readChangedAt,
        archivedChangedAt: row.archivedChangedAt,
        tagsChangedAt: row.tagsChangedAt,
        favoriteChangedAt: row.favoriteChangedAt,
        attributesChangedAt: row.attributesChangedAt,
        deletedAt: row.deletedAt,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid stored link state: ${error.message}');
    }
  }

  /// Throws [FormatException] when a stored row is not a valid link.
  Link toLink() => _link(
    url: row.url,
    normalizedUrl: row.normalizedUrl,
    title: row.title,
    savedAt: row.savedAt,
    tags: row.tags,
    favorite: row.favorite,
    readAt: row.readAt,
    archivedAt: row.archivedAt,
    source: row.source,
    customAttributes: customAttributes,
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
  required String? customAttributes,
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
      customAttributes: customAttributes == null
          ? const {}
          : decodeCustomAttributes(customAttributes),
    );
  } on ArgumentError catch (error) {
    throw FormatException('Invalid link: ${error.message}');
  }
}

/// Converts a sync [LinkState] to the wire and row types (M11).
extension LinkStateToData on LinkState {
  /// A table row for this state in the list of [accountId], last saved by
  /// [clientId], at [changeSeq] in the change feed.
  LinkRow toRow({
    required UuidValue accountId,
    required UuidValue clientId,
    required int changeSeq,
  }) => LinkRow(
    url: link.url,
    normalizedUrl: link.normalizedUrl,
    title: link.title,
    savedAt: link.savedAt,
    tags: link.tags.toList(),
    favorite: link.favorite,
    readAt: link.readAt,
    archivedAt: link.archivedAt,
    source: link.source.name,
    readChangedAt: readChangedAt,
    archivedChangedAt: archivedChangedAt,
    tagsChangedAt: tagsChangedAt,
    favoriteChangedAt: favoriteChangedAt,
    attributesChangedAt: attributesChangedAt,
    deletedAt: deletedAt,
    changeSeq: changeSeq,
    accountId: accountId,
    clientId: clientId,
  );

  LinkStateData toData() => LinkStateData(
    link: link.toData(),
    readChangedAt: readChangedAt,
    archivedChangedAt: archivedChangedAt,
    tagsChangedAt: tagsChangedAt,
    favoriteChangedAt: favoriteChangedAt,
    attributesChangedAt: attributesChangedAt,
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
        attributesChangedAt: attributesChangedAt,
        deletedAt: deletedAt,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid link state: ${error.message}');
    }
  }
}
