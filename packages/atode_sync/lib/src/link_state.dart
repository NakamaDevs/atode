import 'package:atode_core/atode_core.dart';

/// The sync state of one link (M11). Not built yet.
final class LinkState {
  LinkState({
    required this.link,
    required this.readChangedAt,
    required this.archivedChangedAt,
    required this.tagsChangedAt,
    required this.favoriteChangedAt,
    this.deletedAt,
  });

  LinkState.created(Link link)
    : this(
        link: link,
        readChangedAt: link.savedAt,
        archivedChangedAt: link.savedAt,
        tagsChangedAt: link.savedAt,
        favoriteChangedAt: link.savedAt,
      );

  final Link link;
  final DateTime readChangedAt;
  final DateTime archivedChangedAt;
  final DateTime tagsChangedAt;
  final DateTime favoriteChangedAt;
  final DateTime? deletedAt;

  bool get isDeleted => throw UnimplementedError();

  LinkState copyWith({
    Link? link,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => throw UnimplementedError();

  LinkState clampTo(DateTime now, {required Duration slack}) =>
      throw UnimplementedError();
}

LinkState mergeLinkStates(LinkState stored, LinkState incoming) =>
    throw UnimplementedError();
