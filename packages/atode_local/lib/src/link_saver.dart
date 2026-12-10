import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

/// What a save did.
enum SaveOutcome {
  /// The link is new, and the store holds it now.
  created,

  /// The store already had a link with the same normalized URL.
  duplicate,

  /// The URL cannot be saved, for example `chrome://` or an empty text.
  refused,

  /// The store failed.
  failed,
}

/// Turns a URL and a title into a saved link (GH17-AC4).
///
/// It has no badge and no tab: each client shows the [SaveOutcome] its own
/// way.
final class LinkSaver {
  LinkSaver(
    this.store, {
    required this.source,
    this.onCreated,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LinkStore store;

  /// Where the saved links come from, for example
  /// [LinkSource.chromeExtension].
  final LinkSource source;

  /// Called after a save adds a new link, for the sync (M5-AC6). An error in
  /// it does not change the save outcome.
  final void Function(Link link)? onCreated;
  final DateTime Function() _clock;

  /// Saves [url] with [title]. A null title saves an empty one.
  Future<SaveOutcome> save({
    required String? url,
    required String? title,
  }) async {
    final Link link;
    try {
      link = Link.capture(
        url: url ?? '',
        title: title ?? '',
        savedAt: _clock(),
        source: source,
      );
    } on FormatException {
      return SaveOutcome.refused;
    } on ArgumentError {
      return SaveOutcome.refused;
    }
    try {
      final result = await store.save(link);
      if (!result.created) return SaveOutcome.duplicate;
      try {
        onCreated?.call(result.link);
      } on Object {
        // Sync is best effort. The link is saved here either way.
      }
      return SaveOutcome.created;
    } on Object {
      return SaveOutcome.failed;
    }
  }
}
