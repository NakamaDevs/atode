import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:atode_client/atode_client.dart'
    show
        DeviceCredential,
        HandoffException,
        HandoffRequest,
        HandoffResult,
        PostForm,
        revokeDevice;

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_client.dart';
import 'github_sign_in.dart';
import 'passkey_sign_in.dart';
import 'pigeon/share_api.g.dart';
import 'server_connection.dart';
import 'sessions.dart';
import 'share_inbox.dart';
import 'share_text.dart';

/// The state of the app: the saved links, the status line, and sync.
///
/// The token and the server URL stay in [secrets], the secure store
/// (V2-AC15). The links and the sync state stay in the file-backed store.
final class MobileController extends ChangeNotifier {
  MobileController._(
    this._store,
    this._anchors,
    this._saver,
    this._syncer,
    this._settings,
    this._credentials,
    this._check,
    this._secrets,
    this._passkeys,
    this._browser,
    this._postJson,
    this._postForm,
    this._clock,
    this._client,
  );

  /// A controller with the links in [area] and the secrets in [secrets].
  ///
  /// [open], [check], [postJson], and [postForm] reach the server,
  /// [passkeys] shows the passkey sheet, and [browser] opens the GitHub
  /// hand-off. Null uses the real ones. [client] is the app on the server,
  /// or null for the one of this platform.
  factory MobileController.open(
    KeyedStorageArea area, {
    required StorageArea secrets,
    DateTime Function()? clock,
    OpenBackend? open,
    CheckServer? check,
    PasskeyPlatform? passkeys,
    HandoffBrowser? browser,
    PostJson? postJson,
    PostForm? postForm,
    AppClient? client,
  }) {
    final store = KeyedLinkStore(area);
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
      ListAnchorStore(area),
      saver,
      syncer,
      settings,
      credentials,
      check ?? (s) => checkServerpod(s, credentials),
      secrets,
      passkeys ?? PigeonPasskeys(),
      browser ?? PigeonBrowser(),
      postJson ?? transportPostJson,
      postForm ?? transportPostForm,
      clock ?? DateTime.now,
      client ?? AppClient.current,
    );
  }

  /// The account of a passkey sign-in, with the session it is for, so a
  /// pasted token never shows a name (GH-22).
  static const accountKey = 'atode.account.v1';

  /// The installation ID of this app, made one time (GH22-AC7).
  static const installationKey = 'atode.installation.v1';

  final KeyedLinkStore _store;
  final ListAnchorStore _anchors;
  final LinkSaver _saver;
  final LinkSyncer _syncer;
  final SyncSettingsStore _settings;
  final SettingsCredentialStore _credentials;
  final CheckServer _check;
  final StorageArea _secrets;
  final PasskeyPlatform _passkeys;
  final HandoffBrowser _browser;
  final PostJson _postJson;
  final PostForm _postForm;
  final DateTime Function() _clock;
  final AppClient _client;

  /// The account name of a passkey or GitHub sign-in, or null for a
  /// pasted token and when sync is off.
  String? accountName;

  /// How the saved session signed in: `passkey` or `github`, or null with
  /// [accountName].
  String? signInMethod;

  /// The links that are not archived, for the main list (GH69-AC11). Only
  /// the links near the screen are in memory (GH-108).
  late final live = LinkWindow(onChange: notifyListeners);

  /// The archived links, for the archive screen (GH69-AC11).
  late final archive = LinkWindow(onChange: notifyListeners);

  /// The Sessions view (GH-126).
  late final sessions = MobileSessions(
    _store,
    changeLinks: _syncer.changeAll,
    changed: _show,
  );

  /// The tags that each link of the main list must have (GH126-AC5). Empty
  /// shows every link.
  List<String> filterTags = const [];

  /// Shows only the links with each of [tags] in the main list. With no
  /// tag, the full list comes back at its stored place.
  Future<void> filterByTags(Iterable<String> tags) async {
    filterTags = [
      for (final tag in tags)
        if (tag.trim().isNotEmpty) tag.trim(),
    ];
    notifyListeners();
    try {
      await _showLive(another: true);
    } on Object {
      // Keep the list that the screen shows.
    }
  }

  /// Reads the main list again. With [another], it goes to the stored place
  /// of the full list, or to the top of a filtered one.
  Future<void> _showLive({bool another = false}) async {
    final tags = filterTags;
    var links = await _store.snapshot(LinkView.live);
    for (final tag in tags) {
      links = await links.matching(TagMatch((other) => other == tag));
    }
    final place = another && tags.isEmpty
        ? await _anchors.read(LinkView.live.name)
        : null;
    // The person changed the filter during the search.
    if (!identical(tags, filterTags)) return;
    await live.show(links, another: another, at: place);
  }

  /// Reads both lists again. Each one stays at its place (GH108-AC9).
  Future<void> _showLinks({bool first = false}) async {
    await _showLive(another: first);
    await archive.show(
      await _store.snapshot(LinkView.archived),
      another: first,
      at: first ? await _anchors.read(LinkView.archived.name) : null,
    );
    await sessions.refresh();
    if (checked.isEmpty) return;
    final stored = await _store.findAll(checked);
    checked = {
      for (final key in checked)
        if (stored[key]?.isArchived ?? false) key,
    };
  }

  /// Stores the place of the main list for the next start (GH108-AC10).
  /// A filtered list has no stored place.
  Future<void> keepPlace() async {
    if (filterTags.isEmpty) await _keepPlace(live, LinkView.live);
  }

  /// Stores the place of the archive.
  Future<void> keepArchivePlace() async =>
      _keepPlace(archive, LinkView.archived);

  Future<void> _keepPlace(LinkWindow window, LinkView view) async {
    try {
      await _anchors.write(view.name, await window.anchor());
    } on Object {
      // The place is only a convenience: the next start is at the top.
    }
  }

  /// The normalized URLs of the checked archived links (GH69-AC12).
  Set<String> checked = {};

  /// Checks the archived [link], or clears its check box.
  void toggleChecked(Link link) {
    if (!checked.remove(link.normalizedUrl)) checked.add(link.normalizedUrl);
    notifyListeners();
  }

  /// Checks every archived link, or none when all are checked.
  Future<void> checkAll() async {
    final all = await archive.keys();
    checked = checked.containsAll(all) && all.isNotEmpty ? {} : all;
    notifyListeners();
  }

  /// Deletes the archived links of [keys] with one write, and starts the
  /// sync that pushes the tombstones (GH69-AC12). The caller asks first.
  Future<void> deleteArchived(Iterable<String> keys) async {
    await _syncer.deleteArchived(keys);
    await _showLinks();
    notifyListeners();
  }

  /// The result of the last share, or null before the first one.
  String? status;

  /// When the app set [status].
  DateTime? statusAt;

  /// How long a new activity can show the message of the one before it.
  static const statusAge = Duration(minutes: 1);

  /// Takes [text] from the saved state of the activity, unless it is about
  /// an old share (GH169-AC3).
  void restoreStatus(String? text, DateTime? at) {
    if (text == null || at == null) return;
    if (_clock().difference(at).abs() > statusAge) return;
    status = text;
    statusAt = at;
  }

  /// The server URL of the saved settings, or null when sync is off. The
  /// token never leaves the secure store.
  String? serverUrl;

  /// The one line of the sync screen about the current connection
  /// (GH22-AC19). It names the host, never the token.
  String get connection {
    final url = serverUrl;
    if (url == null) return 'Sync is off.';
    final host = Uri.parse(url).authority;
    final name = accountName;
    if (name == null) return 'Connected to $host with a saved token.';
    return signInMethod == 'github'
        ? 'Signed in with GitHub as $name, on $host.'
        : 'Signed in with a passkey as $name, on $host.';
  }

  /// The sync line, or null when sync is off. It never holds a token or a
  /// server message (V2-AC17).
  String? syncLine;

  /// Reads the saved links and the sync state.
  Future<void> load() async {
    await _showLinks(first: true);
    await _readSync();
    notifyListeners();
  }

  /// How often the lists read the store while a sync runs.
  static const syncRefresh = Duration(seconds: 2);

  /// Syncs now when sync is on, then shows the result (GH20-AC4). Never
  /// throws.
  Future<void> sync() async {
    if (await _readSettings() == null) return;
    // A first sync of a large library takes minutes. Its links show while
    // it runs (GH-108 Decision 17).
    var reading = false;
    final timer = Timer.periodic(syncRefresh, (_) async {
      if (reading) return;
      reading = true;
      await _show();
      reading = false;
    });
    try {
      await _syncer.requestSync();
    } finally {
      timer.cancel();
    }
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

  /// Signs in with a passkey of this phone, stores the device session in
  /// the secure store only, and syncs (GH22-AC12). Returns the message of
  /// the sync screen. A sign-in that fails stores nothing (GH22-AC13).
  Future<String> signInWithPasskey({required String serverUrl}) async {
    final url = _signInUrl(serverUrl);
    if (url.message case final message?) return message;
    final HandoffResult result;
    try {
      result = await passkeySignIn(
        serverUrl: url.url!,
        platform: _passkeys,
        post: _postJson,
        installationId: await _installationId(),
        client: _client,
        clock: _clock,
      );
    } on PasskeyException catch (error) {
      return error.message(_client);
    }
    return _keep(url.url!, result, method: 'passkey');
  }

  /// Signs in through the GitHub hand-off in the sign-in browser
  /// (GH22-AC14): the server's page, a one-time code on the `https`
  /// redirect, and the trade with the PKCE verifier. A hand-off that fails
  /// stores nothing. Returns the message of the sync screen.
  Future<String> signInWithGitHub({required String serverUrl}) async {
    final url = _signInUrl(serverUrl);
    if (url.message case final message?) return message;
    final host = Uri.parse(url.url!).host;
    final request = HandoffRequest.create(
      serverUrl: url.url!,
      clientId: _client.id,
      redirectUri: 'https://$host${_client.redirectPath}',
      label: _client.label,
      installationId: await _installationId(),
    );
    final String returned;
    try {
      returned = await _browser.open(
        request.authorizeUrl.toString(),
        host,
        _client.redirectPath,
      );
    } on PlatformException catch (error) {
      return switch (error.code) {
        'canceled' => 'You stopped the sign-in.',
        'unverified' => AppClient.unverified(host),
        _ => 'The GitHub sign-in did not open. Use a passkey or a token.',
      };
    }
    final HandoffResult result;
    try {
      final code = request.readRedirect(Uri.parse(returned));
      result = await request.exchange(code, _postForm, clock: _clock);
    } on HandoffException catch (error) {
      return error.message;
    } on FormatException {
      return 'Sign-in failed.';
    }
    return _keep(url.url!, result, method: 'github');
  }

  /// Whether this phone can sign in with GitHub (GH22-AC11).
  Future<bool> gitHubSignInAvailable() => _browser.available();

  /// The server URL of a sign-in, or the message that refuses it.
  ({String? url, String? message}) _signInUrl(String serverUrl) {
    final String url;
    try {
      url = SyncSettings.parseServerUrl(serverUrl);
    } on FormatException catch (error) {
      return (url: null, message: error.message);
    }
    if (!Uri.parse(url).isScheme('https') &&
        !loopbackHosts.contains(Uri.parse(url).host)) {
      return (url: null, message: httpOnlyLoopback);
    }
    return (url: url, message: null);
  }

  /// Stores the device session of a sign-in in the secure store only, and
  /// syncs.
  Future<String> _keep(
    String url,
    HandoffResult result, {
    required String method,
  }) async {
    final next = SyncSettings.parse(
      serverUrl: url,
      token: result.credential.token,
    );
    await _credentials.forget();
    await _settings.write(next);
    // The read inside the lock tells the store which settings the pair is
    // for.
    await _credentials.locked(() async {
      await _credentials.read();
      await _credentials.write(result.credential);
    });
    await _secrets.set(accountKey, {
      'name': result.accountName,
      'session': result.credential.sessionId,
      'method': method,
    });
    await _readSync();
    notifyListeners();
    final check = await _check(next);
    unawaited(_syncer.settingsChanged(next).then((_) => _show()));
    return 'Signed in as ${result.accountName}. ${check.message}';
  }

  Future<String> _installationId() async {
    final stored = await _secrets.get(installationKey);
    if (stored is String && _installation.hasMatch(stored)) return stored;
    final random = Random.secure();
    final id = base64Url
        .encode([for (var i = 0; i < 24; i++) random.nextInt(256)])
        .replaceAll('=', '');
    await _secrets.set(installationKey, id);
    return id;
  }

  static final _installation = RegExp(r'^[A-Za-z0-9_-]{8,64}$');

  /// The hosts of this phone, the only ones that plain `http` may reach.
  static const loopbackHosts = {'localhost', '127.0.0.1', '::1'};

  static const httpOnlyLoopback =
      'Use https. Plain http works only for a server on this phone.';

  /// Removes the settings and the access token. The links stay
  /// (GH20-AC6).
  ///
  /// After a passkey sign-in it first signs the device out on the server,
  /// and deletes the session also when that call fails (GH22-AC15). A
  /// pasted token is not revoked: the person may use it elsewhere.
  Future<void> signOut() async {
    final current = await _readSettings();
    if (current != null && await _passkeySession(current) != null) {
      await revokeDevice(current.serverUrl, current.token, _postForm);
    }
    await _secrets.remove(accountKey);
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

  /// The account of [settings] when a passkey or GitHub sign-in stored
  /// them, or null.
  Future<({String name, String method})?> _passkeySession(
    SyncSettings settings,
  ) async {
    try {
      final stored = await _secrets.get(accountKey);
      final session = DeviceCredential(token: settings.token).sessionId;
      if (stored is! Map || session == null || stored['session'] != session) {
        return null;
      }
      final name = stored['name'];
      final method = stored['method'];
      if (name is! String) return null;
      return (name: name, method: method is String ? method : 'passkey');
    } on Object {
      return null;
    }
  }

  Future<void> _readSync() async {
    final settings = await _readSettings();
    serverUrl = settings?.serverUrl;
    final account = settings == null ? null : await _passkeySession(settings);
    accountName = account?.name;
    signInMethod = account?.method;
    try {
      syncLine = serverUrl == null ? null : syncText(await _syncer.view());
    } on Object {
      syncLine = null;
    }
  }

  /// Reads the links and the sync state again, for example after a sync.
  Future<void> _show() async {
    try {
      await _showLinks();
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

  /// Whether [item] itself saved [url] before: the app ended after the save
  /// and before the delete of the inbox file (GH-169 spec, decision 6).
  Future<bool> _savedBy(SharedItem item, String url) async {
    if (item is! TimedShare) return false;
    try {
      final key = normalizeUrl(url);
      final stored = (await _store.findAll([key]))[key];
      return stored != null && !stored.savedAt.isBefore(item.at);
    } on Object {
      return false;
    }
  }

  /// Saves the link of a share and sets [status] (V2-AC7).
  ///
  /// Returns false only when the save failed, so the inbox keeps the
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
        SaveOutcome.duplicate =>
          await _savedBy(item, found.url) ? 'Saved' : 'Already saved',
        SaveOutcome.refused => 'No link to save',
        SaveOutcome.failed => 'The link was not saved.',
      };
    }
    statusAt = _clock();
    try {
      await _showLinks();
    } on Object {
      // Keep the list that the screen shows.
    }
    notifyListeners();
    return handled;
  }
}
