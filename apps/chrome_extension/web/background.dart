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
const _retryAlarm = 'atode-sync-retry';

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
  // One key for each link (GH-76). The first call moves the old single
  // value, so the worker starts it now.
  final store = KeyedLinkStore(local);
  unawaited(store.ready());
  // The refresh token stays in chrome.storage.local, and the access token
  // in chrome.storage.session (GH54-AC38).
  final credentials = SettingsCredentialStore(
    StorageAreaSyncSettings(local),
    ChromeSessionStorage(),
  );
  // The popup commands and the sync share one lock on the store (M11-AC17).
  final storeLock = SerialLock();
  final syncer = LinkSyncer(
    store: store,
    settings: StorageAreaSyncSettings(local),
    state: SyncStateStore(local),
    open: (settings) => openServerpodBackend(settings, credentials),
    storeLock: storeLock,
    retryAlarm: (after) => createAlarm(_retryAlarm, after),
  );
  final saver = TabSaver(
    store,
    ChromeBadge(),
    onCreated: (link) => syncer.linkCreated(link.normalizedUrl),
  );
  void settingsChanged(SyncSettings? settings) {
    if (settings == null) unawaited(credentials.forget());
    unawaited(syncer.settingsChanged(settings));
  }

  // "Sign in" of the options page: the browser hand-off (GH-53).
  final signIn = SignInCommands(
    settings: StorageAreaSyncSettings(local),
    credentials: credentials,
    session: ChromeSessionStorage(),
    local: local,
    post: postForm,
    check: (settings) => checkServerpod(settings, credentials),
    onChanged: settingsChanged,
  );
  final commands = WorkerCommands(
    store,
    saver,
    settings: SettingsCommands(
      StorageAreaSyncSettings(local),
      (settings) => checkServerpod(settings, credentials),
      onChanged: settingsChanged,
      // Sign out ends the device on the server too (GH53-AC32).
      onClear: signIn.signedOut,
    ),
    signIn: signIn,
    sync: syncer.requestSync,
    lock: storeLock,
    onChanged: syncer.recordChange,
    onDeleted: syncer.recordDelete,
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
  // A sync that waits after a 429 for longer than a timer can (GH38-AC8).
  addAlarmListener(_retryAlarm, syncer.requestSync);

  // The same handler the popup's save message uses (M3-AC8).
  exposeOnGlobal(
    'atodeSaveTab',
    (tab) => commands.handle({'type': 'save', 'tab': tab}),
  );

  // Every listener is in place. Sync once each time the worker starts
  // (M5-AC6); a run without settings does nothing.
  syncer.requestSync();
}
