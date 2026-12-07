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
  LinkSaver(
    this.store,
    this.badge, {
    this.onCreated,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LinkStore store;
  final Badge badge;

  /// Called after a save adds a new link, for the sync (M5-AC6). An error in
  /// it does not change the save outcome.
  final void Function(Link link)? onCreated;
  final DateTime Function() _clock;

  /// Saves the page [url] with [title], and shows the outcome on [tabId].
  Future<SaveOutcome> saveTab({
    required int? tabId,
    required String? url,
    required String? title,
  }) async {
    final outcome = await _save(url, title ?? '');
    if (tabId != null) {
      try {
        await badge.show(tabId, outcome.badgeText);
      } on Object {
        // The badge is only a hint, and the tab may be gone. The save
        // already has its outcome, so a badge error must not change it.
      }
    }
    return outcome;
  }

  /// Saves what a "Save to Atode" menu click points at: the link when
  /// [linkUrl] is set, with an empty title, otherwise the page.
  Future<SaveOutcome> saveFromMenu({
    required int? tabId,
    required String? pageUrl,
    required String? pageTitle,
    required String? linkUrl,
  }) => linkUrl != null
      ? saveTab(tabId: tabId, url: linkUrl, title: '')
      : saveTab(tabId: tabId, url: pageUrl, title: pageTitle);

  Future<SaveOutcome> _save(String? url, String title) async {
    final Link link;
    try {
      link = Link.capture(
        url: url ?? '',
        title: title,
        savedAt: _clock(),
        source: LinkSource.chromeExtension,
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
