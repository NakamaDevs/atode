import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:flutter/foundation.dart';

import 'pigeon/share_api.g.dart';
import 'server_connection.dart';
import 'share_text.dart';

/// The state of the app: the saved links, the status line, and sync.
///
/// The token and the server URL stay in [secrets], the secure store
/// (V2-AC15). The links and the sync state stay in the file-backed store.
final class MobileController extends ChangeNotifier {
  MobileController._(
    this._store,
    this._saver,
    this._syncer,
    this._settings,
    this._credentials,
    this._check,
  );

  /// A controller with the links in [area] and the secrets in [secrets].
  ///
  /// [open] and [check] reach the server. Null uses the real server.
  factory MobileController.open(
    StorageArea area, {
    required StorageArea secrets,
    DateTime Function()? clock,
    OpenBackend? open,
    CheckServer? check,
  }) {
    final store = StorageAreaLinkStore(area);
    final settings = StorageAreaSyncSettings(secrets);
    final credentials = SettingsCredentialStore(settings, secrets);
    final syncer = LinkSyncer(
      store: store,
      settings: settings,
      state: SyncStateStore(area),
      open: open ?? (s) => openServerpodBackend(s, credentials),
      clock: clock,
    );
    late final MobileController controller;
    final saver = LinkSaver(
      store,
      // Not a new source name: see the GH-20 spec, decision 9.
      source: LinkSource.manual,
      clock: clock,
      onCreated: (link) => unawaited(
        syncer.linkCreated(link.normalizedUrl).then((_) => controller._show()),
      ),
    );
    return controller = MobileController._(
      store,
      saver,
      syncer,
      settings,
      credentials,
      check ?? (s) => checkServerpod(s, credentials),
    );
  }

  final LinkStore _store;
  final LinkSaver _saver;
  final LinkSyncer _syncer;
  final SyncSettingsStore _settings;
  final SettingsCredentialStore _credentials;
  final CheckServer _check;

  /// The saved links, newest first, archived ones included.
  List<Link> links = const [];

  /// The links that are not archived, for the main list (GH69-AC11).
  List<Link> get liveLinks => [
    for (final link in links)
      if (!link.isArchived) link,
  ];

  /// The archived links, for the archive screen (GH69-AC11).
  List<Link> get archivedLinks => [
    for (final link in links)
      if (link.isArchived) link,
  ];

  /// The normalized URLs of the checked archived links (GH69-AC12).
  Set<String> checked = {};

  /// Checks the archived [link], or clears its check box.
  void toggleChecked(Link link) {
    if (!checked.remove(link.normalizedUrl)) checked.add(link.normalizedUrl);
    notifyListeners();
  }

  /// Checks every archived link, or none when all are checked.
  void checkAll() {
    final all = {for (final link in archivedLinks) link.normalizedUrl};
    checked = checked.containsAll(all) && all.isNotEmpty ? {} : all;
    notifyListeners();
  }

  /// Deletes the archived links of [keys] with one write, and starts the
  /// sync that pushes the tombstones (GH69-AC12). The caller asks first.
  Future<void> deleteArchived(Iterable<String> keys) async {
    await _syncer.deleteArchived(keys);
    links = await _store.list(includeArchived: true);
    final left = {for (final link in links) link.normalizedUrl};
    checked = checked.intersection(left);
    notifyListeners();
  }

  /// The result of the last share, or null before the first one.
  String? status;

  /// The server URL of the saved settings, or null when sync is off. The
  /// token never leaves the secure store.
  String? serverUrl;

  /// The sync line, or null when sync is off. It never holds a token or a
  /// server message (V2-AC17).
  String? syncLine;

  /// Reads the saved links and the sync state.
  Future<void> load() async {
    links = await _store.list(includeArchived: true);
    await _readSync();
    notifyListeners();
  }

  /// Syncs now when sync is on, then shows the result (GH20-AC4). Never
  /// throws.
  Future<void> sync() async {
    if (await _readSettings() == null) return;
    await _syncer.requestSync();
    await _show();
  }

  /// Checks and stores the settings, then syncs. Returns the message for
  /// the sync screen, and whether the settings were stored (GH20-AC1 to
  /// GH20-AC3).
  ///
  /// Invalid input stores nothing and returns the reason. Plain `http` is
  /// only for a server on this phone (GH-20 spec, decision 8): iOS lets
  /// `http` reach `.local` hosts too, so the app refuses them here.
  Future<({String message, bool stored})> connect({
    required String serverUrl,
    required String token,
  }) async {
    final SyncSettings next;
    try {
      next = SyncSettings.parse(serverUrl: serverUrl, token: token);
    } on FormatException catch (error) {
      return (message: error.message, stored: false);
    }
    final url = Uri.parse(next.serverUrl);
    if (url.isScheme('http') && !loopbackHosts.contains(url.host)) {
      return (message: httpOnlyLoopback, stored: false);
    }
    await _credentials.forget();
    await _settings.write(next);
    await _readSync();
    notifyListeners();
    final result = await _check(next);
    unawaited(_syncer.settingsChanged(next).then((_) => _show()));
    return (message: result.message, stored: true);
  }

  /// The hosts of this phone, the only ones that plain `http` may reach.
  static const loopbackHosts = {'localhost', '127.0.0.1', '::1'};

  static const httpOnlyLoopback =
      'Use https. Plain http works only for a server on this phone.';

  /// Removes the settings and the access token. The links stay
  /// (GH20-AC6).
  Future<void> disconnect() async {
    await _settings.clear();
    await _credentials.forget();
    await _syncer.settingsChanged(null);
    await _show();
  }

  Future<SyncSettings?> _readSettings() async {
    try {
      return await _settings.read();
    } on Object {
      return null;
    }
  }

  Future<void> _readSync() async {
    serverUrl = (await _readSettings())?.serverUrl;
    try {
      syncLine = serverUrl == null ? null : syncText(await _syncer.view());
    } on Object {
      syncLine = null;
    }
  }

  /// Reads the links and the sync state again, for example after a sync.
  Future<void> _show() async {
    try {
      links = await _store.list(includeArchived: true);
    } on Object {
      // Keep the list that the screen shows.
    }
    await _readSync();
    notifyListeners();
  }

  /// The sync line for [view], with the time in local time. The same text
  /// as the extension popup.
  static String syncText(SyncView view) {
    String two(int n) => n.toString().padLeft(2, '0');
    final retryAt = view.retryAt?.toLocal();
    if (retryAt != null) {
      return 'Sync waits: too many requests. '
          'Next try at ${two(retryAt.hour)}:${two(retryAt.minute)}.';
    }
    // The shared text names the extension, its first client.
    if (view.error case final error?) {
      return 'Sync failed: ${error.replaceAll('the extension', 'the app')}.';
    }
    final at = view.syncedAt?.toLocal();
    if (at == null) return 'Not synced yet.';
    final synced = 'Synced at ${two(at.hour)}:${two(at.minute)}.';
    // Changes that the server refused and the sync dropped (GH38-AC13).
    final unsynced = view.unsynced;
    if (unsynced == 0) return synced;
    return '$synced $unsynced ${unsynced == 1 ? 'link' : 'links'} '
        'could not sync.';
  }

  /// Saves the link of a share and sets [status] (V2-AC7).
  ///
  /// Returns false only when the save failed, so the iOS inbox keeps the
  /// file for the next try (GH19-AC6).
  Future<bool> receive(SharedItem item) async {
    final found = linkFromShare(item);
    var handled = true;
    if (found == null) {
      status = 'No link to save';
    } else {
      final outcome = await _saver.save(url: found.url, title: found.title);
      handled = outcome != SaveOutcome.failed;
      status = switch (outcome) {
        SaveOutcome.created => 'Saved',
        SaveOutcome.duplicate => 'Already saved',
        SaveOutcome.refused => 'No link to save',
        SaveOutcome.failed => 'The link was not saved.',
      };
    }
    try {
      links = await _store.list(includeArchived: true);
    } on Object {
      // Keep the list that the screen shows.
    }
    notifyListeners();
    return handled;
  }
}
