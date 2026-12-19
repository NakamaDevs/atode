/// The Atode service worker, compiled with dart2js to background.dart.js.
///
/// Every listener is registered synchronously at the start of [main], so
/// Chrome can restart the worker for any event. There is no await before the
/// last listener.
library;

import 'dart:async';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/chrome_api.dart';
import 'package:atode_core/sentry_browser.dart';
import 'package:atode_local/atode_local.dart';

const _menuId = 'atode-save';
const _outboxAlarm = 'atode-outbox';
const _outboxWait = Duration(minutes: 1);

// GH-36: a development build (`-DATODE_SENTRY_LOCAL=true`) reports
// uncaught errors to `sentry local` on 127.0.0.1. A release build has the
// constant false, so dart2js drops the reporter (GH36-AC7).
const _sentryLocal = bool.fromEnvironment('ATODE_SENTRY_LOCAL');
const _sentryLocalPort = int.fromEnvironment(
  'ATODE_SENTRY_LOCAL_PORT',
  defaultValue: 8969,
);

void main() {
  if (_sentryLocal) {
    runWithSentryLocal('atode_extension_worker', _sentryLocalPort, _start);
  } else {
    _start();
  }
}

void _start() {
  final local = ChromeLocalStorage();
  final settings = StorageAreaSyncSettings(local);
  // The refresh token stays in chrome.storage.local, and the access token
  // in chrome.storage.session (GH54-AC38).
  final credentials = SettingsCredentialStore(settings, ChromeSessionStorage());
  // The extension keeps no link library: each read and each change goes
  // to the server, and only the saves that wait stay here (GH-77, Part 4).
  final links = LinkService(
    settings: settings,
    open: (settings) => openRemoteLinks(settings, credentials),
    area: local,
    armAlarm: () => createAlarm(_outboxAlarm, _outboxWait),
  );
  final saver = TabSaver(links.save, ChromeBadge());
  void settingsChanged(SyncSettings? settings) {
    if (settings == null) {
      unawaited(credentials.forget());
      unawaited(links.signedOut());
    } else {
      // A new server: the saves that waited can go now (GH77-AC39).
      unawaited(links.sendOutbox());
    }
  }

  // "Sign in" of the options page: the browser hand-off (GH-53).
  final signIn = SignInCommands(
    settings: settings,
    credentials: credentials,
    session: ChromeSessionStorage(),
    local: local,
    post: postForm,
    check: (settings) => checkServerpod(settings, credentials),
    onChanged: settingsChanged,
  );
  final tabOptions = TabOptionsStore(local);
  // All tabs of a window as links with one tag (GH-109).
  final sessions = SessionService(
    settings: settings,
    open: (settings) => openRemoteLinks(settings, credentials),
    tabs: ChromeTabs(),
    badge: ChromeBadge(),
    options: tabOptions,
  );
  final toolbar = ToolbarActions(
    options: tabOptions,
    saver: saver,
    sessions: sessions,
    showPopup: showActionPopup,
  );
  final commands = WorkerCommands(
    links,
    saver,
    settings: SettingsCommands(
      settings,
      (settings) => checkServerpod(settings, credentials),
      onChanged: settingsChanged,
      // Sign out ends the device on the server too (GH53-AC32).
      onClear: signIn.signedOut,
    ),
    signIn: signIn,
    sessions: sessions,
    toolbar: toolbar,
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
  for (final item in ToolbarActions.menu.entries) {
    createMenuOnInstall(item.key, item.value, contexts: ['action']);
  }
  addActionMenuListener(ToolbarActions.menu.keys.toSet(), toolbar.run);
  addActionListener(toolbar.clicked);
  addCommandListener(toolbar.run);
  startWithBrowser();
  addMessageListener(commands.handle);
  // The saves that wait go again each minute (GH77-AC39).
  addAlarmListener(_outboxAlarm, links.sendOutbox);

  // The same handler the popup's save message uses (M3-AC8).
  exposeOnGlobal(
    'atodeSaveTab',
    (tab) => commands.handle({'type': 'save', 'tab': tab}),
  );

  unawaited(toolbar.start().catchError((Object _) {}));

  // Every listener is in place. Each start removes the library of an older
  // version once (GH77-AC42), then sends the saves that wait.
  unawaited(
    removeOldLibrary(
      local,
      links.outbox,
    ).catchError((Object _) => false).whenComplete(links.sendOutbox),
  );
}
