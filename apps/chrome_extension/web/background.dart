/// The Atode service worker, compiled with dart2js to background.dart.js.
///
/// Every listener is registered synchronously at the start of [main], so
/// Chrome can restart the worker for any event. There is no await before the
/// last listener.
library;

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/chrome_api.dart';

const _menuId = 'atode-save';

void main() {
  final store = ChromeStorageLinkStore(ChromeLocalStorage());
  final saver = LinkSaver(store, ChromeBadge());
  final commands = WorkerCommands(
    store,
    saver,
    settings: SettingsCommands(
      SyncSettingsStore(ChromeLocalStorage()),
      checkServerpod,
    ),
  );

  createMenuOnInstall(_menuId, 'Save to Atode');
  addMenuClickListener(_menuId, (click) {
    saver.saveFromMenu(
      tabId: click.tabId,
      pageUrl: click.pageUrl,
      pageTitle: click.tabTitle,
      linkUrl: click.linkUrl,
    );
  });
  addMessageListener(commands.handle);

  // The same handler the popup's save message uses (M3-AC8).
  exposeOnGlobal(
    'atodeSaveTab',
    (tab) => commands.handle({'type': 'save', 'tab': tab}),
  );
}
