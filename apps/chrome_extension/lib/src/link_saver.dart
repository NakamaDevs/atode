import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

/// Shows a short text on the toolbar button for one tab.
abstract interface class Badge {
  Future<void> show(int tabId, String text);
}

/// What a save did. [badgeText] is what the toolbar shows for it.
enum SaveOutcome {
  created('✓'),
  duplicate('='),
  refused('!'),
  failed('!');

  const SaveOutcome(this.badgeText);

  final String badgeText;
}

/// Turns a tab or a context-menu click into a saved link.
final class LinkSaver {
  LinkSaver(this.store, this.badge, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final LinkStore store;
  final Badge badge;
  final DateTime Function() _clock;

  /// Saves the page [url] with [title], and shows the outcome on [tabId].
  Future<SaveOutcome> saveTab({
    required int? tabId,
    required String? url,
    required String? title,
  }) => throw UnimplementedError();

  /// Saves what a "Save to Atode" menu click points at: the link when
  /// [linkUrl] is set, with an empty title, otherwise the page.
  Future<SaveOutcome> saveFromMenu({
    required int? tabId,
    required String? pageUrl,
    required String? pageTitle,
    required String? linkUrl,
  }) => throw UnimplementedError();
}
