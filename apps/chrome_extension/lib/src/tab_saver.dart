import 'link_service.dart';

/// Shows a short text on the toolbar button for one tab.
abstract interface class Badge {
  Future<void> show(int tabId, String text);
}

/// What the toolbar shows for each [SaveStatus].
extension SaveStatusBadge on SaveStatus {
  String get badgeText => switch (this) {
    SaveStatus.created => '✓',
    SaveStatus.duplicate => '=',
    SaveStatus.queued => '…',
    SaveStatus.refused || SaveStatus.failed => '!',
  };
}

/// Saves one page. [LinkService.save] is the real one.
typedef SavePage = Future<({SaveStatus outcome, String? error})> Function({
  required String? url,
  required String? title,
});

/// Turns a tab or a context-menu click into a saved link, and shows the
/// outcome on the tab's badge.
final class TabSaver {
  TabSaver(this.save, this.badge);

  final SavePage save;
  final Badge badge;

  /// Saves the page [url] with [title], and shows the outcome on [tabId].
  Future<({SaveStatus outcome, String? error})> saveTab({
    required int? tabId,
    required String? url,
    required String? title,
  }) async {
    final result = await save(url: url, title: title);
    if (tabId != null) {
      try {
        await badge.show(tabId, result.outcome.badgeText);
      } on Object {
        // The badge is only a hint, and the tab may be gone. The save
        // already has its outcome, so a badge error must not change it.
      }
    }
    return result;
  }

  /// Saves what a "Save to Atode" menu click points at: the link when
  /// [linkUrl] is set, with an empty title, otherwise the page.
  Future<({SaveStatus outcome, String? error})> saveFromMenu({
    required int? tabId,
    required String? pageUrl,
    required String? pageTitle,
    required String? linkUrl,
  }) => linkUrl != null
      ? saveTab(tabId: tabId, url: linkUrl, title: '')
      : saveTab(tabId: tabId, url: pageUrl, title: pageTitle);
}
