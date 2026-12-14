import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart' show LinkState;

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
    customAttributes: customAttributesJson,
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
        // A server before GH-41 sends no attributes.
        customAttributes: customAttributes == null
            ? const {}
            : decodeCustomAttributes(customAttributes!),
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid link: ${error.message}');
    }
  }
}

/// Converts a sync [LinkState] to the wire type (M11).
extension LinkStateToData on LinkState {
  /// This state as it travels on the wire.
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
