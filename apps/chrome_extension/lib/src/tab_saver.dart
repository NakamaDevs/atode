import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';

/// Shows a short text on the toolbar button for one tab.
abstract interface class Badge {
  Future<void> show(int tabId, String text);
}

/// What the toolbar shows for each [SaveOutcome].
extension SaveOutcomeBadge on SaveOutcome {
  String get badgeText => switch (this) {
    SaveOutcome.created => '✓',
    SaveOutcome.duplicate => '=',
    SaveOutcome.refused || SaveOutcome.failed => '!',
  };
}

/// Turns a tab or a context-menu click into a saved link, and shows the
/// outcome on the tab's badge. The save itself is the shared [LinkSaver].
final class TabSaver {
  TabSaver(
    LinkStore store,
    this.badge, {
    void Function(Link link)? onCreated,
    DateTime Function()? clock,
  }) : saver = LinkSaver(
         store,
         source: LinkSource.chromeExtension,
         onCreated: onCreated,
         clock: clock,
       );

  final LinkSaver saver;
  final Badge badge;

  /// Saves the page [url] with [title], and shows the outcome on [tabId].
  Future<SaveOutcome> saveTab({
    required int? tabId,
    required String? url,
    required String? title,
  }) async {
    final outcome = await saver.save(url: url, title: title);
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
}
