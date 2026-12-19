import 'session_service.dart';
import 'tab_options.dart';
import 'tab_saver.dart';

/// What the toolbar button, its menu, and the keyboard shortcuts do
/// (GH-109 decisions 15 to 17).
final class ToolbarActions {
  ToolbarActions({
    required this.options,
    required this.saver,
    required this.sessions,
    required this.showPopup,
  });

  /// The IDs of the menu items and the names of the manifest commands.
  static const saveTab = 'save-tab';
  static const saveAllTabs = 'save-all-tabs';
  static const openAtode = 'open-atode';

  /// The items of the menu of the toolbar button.
  static const menu = {
    saveTab: 'Save this tab',
    saveAllTabs: 'Save all tabs',
    openAtode: 'Open Atode',
  };

  final TabOptionsStore options;
  final TabSaver saver;
  final SessionService sessions;

  /// Sets if a click opens the popup. With no popup, Chrome sends the
  /// click to the worker.
  final Future<void> Function(bool on) showPopup;

  /// Sets the click from the stored options. Chrome forgets it at a
  /// restart, so each start of the worker calls this.
  Future<void> start() async =>
      showPopup(!(await options.read()).clickSavesAll);

  Future<void> setOptions(TabOptions next) async {
    await options.write(next);
    await showPopup(!next.clickSavesAll);
  }

  /// A click with no popup.
  Future<void> clicked(BrowserTab? tab) => run(saveAllTabs, tab);

  /// Runs the action [id] for [tab], the active tab.
  Future<void> run(String id, BrowserTab? tab) async {
    switch (id) {
      case saveTab when tab != null:
        await saver.saveTab(tabId: tab.id, url: tab.url, title: tab.title);
      case saveAllTabs when tab != null:
        await sessions.save(windowId: tab.windowId);
      case openAtode:
        await sessions.openWeb();
    }
  }
}
