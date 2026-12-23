import 'dart:convert';
import 'dart:io' show Directory;
import 'dart:math';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_client/atode_client.dart'
    show
        BackupReportData,
        DeviceCredential,
        LinkQuery,
        ServerpodClientHttpException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:crypto/crypto.dart';

import 'atode_api.dart';
import 'sign_in/sign_in.dart';
import 'store/profile.dart';
import 'store/profile_area.dart';
import 'sync/link_sync.dart';
import 'sync/storage_area.dart';
import 'sync/sync_state.dart';
import 'vault/token_vault.dart';
import 'vault/vault_credential_store.dart';

/// The short name of a link in the terminal: the first 8 hexadecimal
/// characters of the SHA-256 of its normalized URL (GH34-AC13). It is the
/// same on every device.
String linkRef(Link link) => _digest(link.normalizedUrl).substring(0, 8);

String _digest(String normalizedUrl) =>
    sha256.convert(utf8.encode(normalizedUrl)).toString();

/// The profile has no token or no server URL yet.
final class NotSignedInException implements Exception {
  const NotSignedInException();

  @override
  String toString() => 'NotSignedInException';
}

/// The server refused the token of the profile.
final class TokenRefusedException implements Exception {
  const TokenRefusedException();

  @override
  String toString() => 'TokenRefusedException';
}

/// The server did not answer, or answered with an error. [message] never
/// holds a server message.
final class ServerException implements Exception {
  const ServerException(this.message);

  final String message;

  @override
  String toString() => 'ServerException: $message';
}

/// No saved link matches a ref or a URL.
final class NoSuchLinkException implements Exception {
  const NoSuchLinkException(this.query);

  final String query;

  @override
  String toString() => 'NoSuchLinkException';
}

/// More than one saved link matches a ref.
final class LinkNotUniqueException implements Exception {
  LinkNotUniqueException(this.query, Iterable<Link> matches)
    : matches = List.unmodifiable(matches);

  final String query;
  final List<Link> matches;

  @override
  String toString() => 'LinkNotUniqueException';
}

/// A link that a delete names is not archived (GH69-AC8).
final class LinkNotArchivedException implements Exception {
  const LinkNotArchivedException(this.query, this.link);

  final String query;
  final Link link;

  @override
  String toString() => 'LinkNotArchivedException';
}

/// Another session has the new name of a session (GH-126).
final class SessionExistsException implements Exception {
  const SessionExistsException();

  @override
  String toString() => 'SessionExistsException';
}

/// Saves, finds, changes, and syncs the links of one profile.
///
/// This is the surface that the commands, the Alfred workflow (#28), the
/// MCP server (#29), and the desktop app (#30) share. A change goes to the
/// local copy and its queue first, so it works with no network; [sync]
/// sends the queue and pulls the changes made elsewhere. [list] and
/// [search] read the local copy and make no call.
/// The result of [AtodeService.readArticle] (GH-73 step 3).
enum ArticleReadStatus {
  /// The server has the text: [ArticleRead.markdown].
  text,

  /// The server has no article for the link.
  none,

  /// The profile has no server URL or token. No call was made.
  notSignedIn,

  /// The server answered HTTP 404: it has no `article` endpoint.
  serverTooOld,

  /// Another error: no network, a refused token, or a server error.
  failed,
}

/// The article text of one link, or why there is none.
final class ArticleRead {
  const ArticleRead(this.status, [this.markdown]);

  final ArticleReadStatus status;

  /// The Markdown text when [status] is [ArticleReadStatus.text].
  final String? markdown;
}

final class AtodeService {
  AtodeService({
    required this.profile,
    required KeyedStorageArea area,
    required this.vault,
    this.folder,
    this.open = openServerpodApi,
    StepLock? lock,
    DateTime Function()? clock,
    Random? random,
    Future<void> Function(Duration wait)? delay,
  }) : settings = ProfileSettings(area),
       store = KeyedLinkStore(area),
       area = area,
       _clock = _toMilliseconds(clock ?? DateTime.now) {
    links = LinkSync(
      store: store,
      state: SyncStateStore(area),
      lock: lock,
      clock: _clock,
      random: random,
      delay: delay,
    );
  }

  /// The name of the profile: the account of its token in the vault.
  final String profile;

  final TokenVault vault;

  /// The folder of the profile on disk, for the files that are not in the
  /// storage area, such as the checkpoint of an import. Null when the
  /// profile has no folder, as in a test.
  final Directory? folder;

  /// Opens the connection to the server.
  final OpenApi open;

  final ProfileSettings settings;
  final KeyedLinkStore store;

  /// The storage of the profile: the links, the settings, and the queue.
  final KeyedStorageArea area;

  /// The queue and the sync run.
  late final LinkSync links;

  final DateTime Function() _clock;

  /// The times of the other clients have milliseconds, so the times of
  /// this one have no microseconds either.
  static DateTime Function() _toMilliseconds(DateTime Function() clock) =>
      () => DateTime.fromMillisecondsSinceEpoch(
        clock().millisecondsSinceEpoch,
        isUtc: true,
      );

  /// Whether the token comes from `ATODE_TOKEN`, so a sign-in stores none.
  bool get tokenFromEnvironment {
    final vault = this.vault;
    return vault is EnvironmentVault && vault.fromEnvironment;
  }

  /// Signs in with [method], stores the token in the vault, and stores
  /// [serverUrl] in the settings (GH34-AC5). With `ATODE_TOKEN` set, no
  /// token is stored.
  ///
  /// Throws [SignInException] when the sign-in gives no credentials, and
  /// [VaultException] when the vault cannot store the token. Then nothing
  /// is stored.
  Future<SignedIn> signIn(SignIn method, String serverUrl) async {
    final signedIn = await method.signIn(serverUrl);
    if (!tokenFromEnvironment) {
      // A refresh of another process can be in flight. Its pair must not
      // replace this sign-in.
      await credentials.locked(() => credentials.write(signedIn.credential));
    }
    await links.lock.run(() async {
      await settings.setServerUrl(signedIn.serverUrl);
      // The token can belong to another account on the same server.
      await links.pullAgain();
    });
    return signedIn;
  }

  /// The server and the token of the device session that a sign-out ends
  /// on the server (GH53-AC28), or null.
  ///
  /// A pasted token that the server did not trade is not a device session,
  /// and a token from the environment is not this profile's to end.
  Future<({String serverUrl, String token})?> deviceSession() async {
    if (tokenFromEnvironment) return null;
    final serverUrl = await settings.serverUrl();
    final credential = await credentials.read();
    if (serverUrl == null || credential == null || !credential.rotates) {
      return null;
    }
    return (serverUrl: serverUrl, token: credential.token);
  }

  /// Deletes the token from the vault, and keeps the local copy and the
  /// server URL (GH34-AC8). Returns whether a token was stored.
  ///
  /// It waits for a refresh of another process, which would store its new
  /// pair after the delete.
  Future<bool> signOut() => credentials.locked(() => vault.delete(profile));

  /// The credentials of the profile in the vault (GH54-AC32).
  late final VaultCredentialStore credentials = VaultCredentialStore(
    vault,
    profile,
    folder: folder,
  );

  /// The server URL and the credential, or null when one is missing.
  Future<({String serverUrl, DeviceCredential credential})?> _session() async {
    final serverUrl = await settings.serverUrl();
    if (serverUrl == null) return null;
    final credential = await credentials.read();
    if (credential == null) return null;
    return (serverUrl: serverUrl, credential: credential);
  }

  /// Opens a connection with the credentials of the profile, for work that
  /// talks to the server directly, such as an import. The caller closes
  /// [AtodeApi].
  ///
  /// `credential` is a short mark of the credentials, 8 hexadecimal
  /// characters: the start of the device session id, which stays the same
  /// after each rotation (GH54-AC36), or for a token that does not rotate
  /// the start of its SHA-256. It tells two credentials apart in a file,
  /// and no token can be made from it.
  ///
  /// Throws [NotSignedInException].
  Future<({String serverUrl, String credential, AtodeApi api})>
  openApi() async {
    final session = await _session();
    if (session == null) throw const NotSignedInException();
    return (
      serverUrl: session.serverUrl,
      credential: credentialMark(session.credential),
      api: open(session.serverUrl, credentials),
    );
  }

  /// Reads the article text of the link [normalizedUrl] from the server
  /// with one call (GH-73 step 3). It never throws: an error gives
  /// [ArticleReadStatus.failed].
  Future<ArticleRead> readArticle(String normalizedUrl) async {
    final AtodeApi api;
    try {
      api = (await openApi()).api;
    } on NotSignedInException {
      return const ArticleRead(ArticleReadStatus.notSignedIn);
    } on Exception {
      return const ArticleRead(ArticleReadStatus.failed);
    }
    try {
      final markdown = await api.readArticle(normalizedUrl);
      return markdown == null
          ? const ArticleRead(ArticleReadStatus.none)
          : ArticleRead(ArticleReadStatus.text, markdown);
    } on ServerpodClientHttpException catch (error) {
      return ArticleRead(
        error.statusCode == 404
            ? ArticleReadStatus.serverTooOld
            : ArticleReadStatus.failed,
      );
    } on Exception {
      return const ArticleRead(ArticleReadStatus.failed);
    } finally {
      api.close();
    }
  }

  /// One page of the links on the server that match [query] (GH-97).
  /// Throws [NotSignedInException], and what [AtodeApi.findLinks] throws.
  Future<LinkFindPage> findLinks(
    LinkQuery query, {
    String? cursor,
    int limit = 50,
  }) async {
    final api = (await openApi()).api;
    try {
      return await api.findLinks(query, limit, cursor);
    } finally {
      api.close();
    }
  }

  /// Whether the profile has a server URL and a token. It makes no call,
  /// so it does not say if the server accepts the token.
  ///
  /// Throws [VaultException] when the vault does not answer.
  Future<bool> hasCredentials() async => await _session() != null;

  /// Asks the server if it accepts the token, and returns the server URL.
  ///
  /// Throws [NotSignedInException], [TokenRefusedException], or
  /// [ServerException].
  Future<String> checkSignIn() async {
    final session = await _session();
    if (session == null) throw const NotSignedInException();
    final api = open(session.serverUrl, credentials);
    try {
      await api.check();
      return session.serverUrl;
    } on ServerpodClientHttpException catch (error) {
      if (error.statusCode == 401) throw const TokenRefusedException();
      throw ServerException(describeSyncError(error));
    } on Object catch (error) {
      throw ServerException(describeSyncError(error));
    } finally {
      api.close();
    }
  }

  /// Saves [url] in the local copy and queues it (GH34-AC10). A URL that is
  /// already saved comes back with `created: false`.
  ///
  /// Throws [FormatException] when [url] is not an http or https URL.
  Future<SaveResult> save(String url, {String title = ''}) {
    final Link link;
    try {
      link = Link.capture(
        url: url,
        title: title,
        savedAt: _clock(),
        source: LinkSource.manual,
      );
    } on ArgumentError catch (error) {
      throw FormatException('${error.message}');
    }
    return links.saveLocal(link);
  }

  /// The saved links, newest first. Archived links are left out unless
  /// [includeArchived]; with [unread], read links are left out too.
  ///
  /// With a [limit], also a large one such as [everyLink], it reads only
  /// the links that it returns (GH95-AC1). With none, it keeps every link in
  /// memory for the next call, for an app that stays open.
  Future<List<Link>> list({
    bool unread = false,
    bool includeArchived = false,
    int? limit,
  }) async {
    if (limit != null) {
      return page(switch ((unread, includeArchived)) {
        (false, false) => LinkView.live,
        (false, true) => LinkView.all,
        (true, false) => LinkView.unread,
        (true, true) => LinkView.allUnread,
      }, limit);
    }
    final all = await store.list(includeArchived: includeArchived);
    return (unread ? all.where((link) => !link.isRead) : all).toList();
  }

  /// The limit that gives every link.
  static const everyLink = 1 << 52;

  /// The newest [limit] links of [view].
  Future<List<Link>> page(LinkView view, int limit) async =>
      _first(await store.snapshot(view), limit);

  static Future<List<Link>> _first(LinkSnapshot snapshot, int limit) async =>
      (await snapshot.read(0, limit)).nonNulls.toList();

  /// The saved links that have every word of [query] in the title or the
  /// URL, with any case, newest first (GH34-AC14). It reads the local copy
  /// only. [limit] is as in [list].
  Future<List<Link>> search(
    String query, {
    bool includeArchived = false,
    int? limit,
  }) async {
    final match = WordsMatch.of(query);
    if (match.words.isEmpty) return const [];
    if (limit != null) {
      final view = includeArchived ? LinkView.all : LinkView.live;
      return _first(await store.matching(view, match), limit);
    }
    final all = await store.list(includeArchived: includeArchived);
    return all.where(match.has).toList();
  }

  /// The one saved link that [refOrUrl] names (GH34-AC15): a URL, or 4 or
  /// more characters from the start of a ref. Archived links count.
  ///
  /// Throws [NoSuchLinkException] or [LinkNotUniqueException].
  Future<Link> find(String refOrUrl) async {
    final query = refOrUrl.trim();
    if (query.contains('://')) {
      final String key;
      try {
        key = normalizeUrl(query);
      } on FormatException {
        throw NoSuchLinkException(query);
      }
      return await store.find(key) ?? (throw NoSuchLinkException(query));
    }
    final prefix = query.toLowerCase();
    if (!RegExp(r'^[0-9a-f]{4,64}$').hasMatch(prefix)) {
      throw NoSuchLinkException(query);
    }
    final matches = await _first(
      await store.matching(
        LinkView.all,
        UrlMatch((url) => _digest(url).startsWith(prefix)),
      ),
      everyLink,
    );
    if (matches.isEmpty) throw NoSuchLinkException(query);
    if (matches.length > 1) throw LinkNotUniqueException(query, matches);
    return matches.single;
  }

  /// Marks the link that [refOrUrl] names as read, and queues the change.
  Future<Link> markRead(String refOrUrl) =>
      _change(refOrUrl, (link, at) => link.isRead ? link : link.markRead(at));

  /// Marks the link that [refOrUrl] names as not read.
  Future<Link> markUnread(String refOrUrl) =>
      _change(refOrUrl, (link, at) => link.markUnread());

  /// Archives the link that [refOrUrl] names.
  Future<Link> archive(String refOrUrl) => _change(
    refOrUrl,
    (link, at) => link.isArchived ? link : link.archive(at),
  );

  /// Sets the `atode` namespace of the link that [refOrUrl] names to
  /// [value]: its note and the highlights that the person made (GH73-AC15).
  /// The change is local first and queued for the sync (GH73-AC17).
  ///
  /// Throws [NoSuchLinkException], or [ArgumentError] when the attributes
  /// then break a GH-41 rule (GH73-AC16). Nothing changes then.
  Future<Link> putAtodeAttributes(
    String refOrUrl,
    Map<String, Object?> value,
  ) async {
    final found = await find(refOrUrl);
    final changed = await links.putAttributesLocal(found.normalizedUrl, value);
    return changed ?? (throw NoSuchLinkException(refOrUrl));
  }

  /// Whether the last sync found a server that does not know
  /// `putAttributes`, so the notes wait in the queue (GH73-AC20).
  Future<bool> attributesWait() async =>
      (await links.state.read()).attributesWait;

  /// Replaces the tags of the link that [refOrUrl] names, with the tag
  /// rules of `Link` (GH73-AC21). The change syncs with the tags clock.
  Future<Link> setTags(String refOrUrl, Iterable<String> tags) =>
      _change(refOrUrl, (link, at) => link.copyWith(tags: tags));

  /// The sessions of the local copy, newest first (GH126-AC1). Archived
  /// links count.
  Future<List<SavedSession>> sessions() => store.sessions();

  /// The links of the session [tag] in the local copy, newest first,
  /// archived links too.
  Future<LinkSnapshot> sessionLinks(String tag) => store.tagged(tag);

  /// Gives the session [tag] the name [name] in each of its links, and
  /// queues the changes (GH126-AC2). Returns the number of links.
  ///
  /// Throws [FormatException] with a message for the person for a name that
  /// is not valid, and [SessionExistsException] for the name of another
  /// session. Nothing changes then.
  Future<int> renameSession(String tag, String name) async {
    final next = sessionTagFor(name);
    if (next == tag) return 0;
    if ((await store.tagged(next)).length > 0) {
      throw const SessionExistsException();
    }
    return _changeSession(tag, (link, at) => replaceTag(link, tag, next));
  }

  /// Removes the tag [tag] of a session from its links. The links stay.
  /// Returns their number.
  Future<int> removeSession(String tag) =>
      _changeSession(tag, (link, at) => replaceTag(link, tag, null));

  /// Archives the links of the session [tag] that are not archived, and
  /// returns their number.
  Future<int> archiveSession(String tag) => _changeSession(
    tag,
    (link, at) => link.isArchived ? link : link.archive(at),
  );

  Future<int> _changeSession(
    String tag,
    Link Function(Link link, DateTime at) change,
  ) async {
    final found = await store.tagged(tag);
    final tagged = await found.read(0, found.length);
    final at = _clock().toUtc();
    return links.changeAllLocal(
      [for (final link in tagged.nonNulls) link.normalizedUrl],
      (current) => change(current, at),
      at,
    );
  }

  /// Deletes the archived links that [refsOrUrls] name, and queues the
  /// deletes (GH69-AC8). Checks every argument first: it throws
  /// [NoSuchLinkException], [LinkNotUniqueException], or
  /// [LinkNotArchivedException], and deletes nothing, when one of them
  /// does not name one archived link. Returns the deleted links.
  Future<List<Link>> deleteArchived(List<String> refsOrUrls) async {
    final found = <Link>[];
    for (final query in refsOrUrls) {
      final link = await find(query);
      if (!link.isArchived) throw LinkNotArchivedException(query, link);
      found.add(link);
    }
    return links.deleteArchivedLocal([
      for (final link in found) link.normalizedUrl,
    ], _clock().toUtc());
  }

  /// Deletes the archived links of [normalizedUrls] and queues the
  /// deletes, for an app that already holds the links (GH69-AC9). A key
  /// of a live link or of no link is skipped. Returns the deleted links.
  Future<List<Link>> deleteArchivedKeys(Iterable<String> normalizedUrls) =>
      links.deleteArchivedLocal(normalizedUrls, _clock().toUtc());

  Future<Link> _change(
    String refOrUrl,
    Link Function(Link link, DateTime at) change,
  ) async {
    final found = await find(refOrUrl);
    final at = _clock().toUtc();
    final changed = await links.changeLocal(
      found.normalizedUrl,
      (current) => change(current, at),
      at,
    );
    return changed ?? (throw NoSuchLinkException(refOrUrl));
  }

  /// Sends the report of one backup to the server (GH71-AC15). Does
  /// nothing when the profile is not signed in. Throws the error of the
  /// call: the caller decides that a failed report changes nothing.
  Future<void> reportBackup(BackupReportData report) async {
    final session = await _session();
    if (session == null) return;
    final api = open(session.serverUrl, credentials);
    try {
      await api.reportBackup(report);
    } finally {
      api.close();
    }
  }

  /// Writes a backup of the local copy into [folder] (GH72-AC9), as the
  /// desktop app does (GH-71). It syncs first when the profile is signed
  /// in. It keeps the newest [keep] backups of [device].
  Future<BackupResult> backupTo(
    Directory folder, {
    required String device,
    required String appVersion,
    int keep = 7,
  }) async {
    await sync();
    final articles = await backupArticles();
    // The lock stays until the end: the write reads the records in pages.
    return links.lock.run(() async {
      final Stream<List<Object?>> pages;
      try {
        pages = await storedLinkPages(area);
      } on FormatException {
        return const BackupFailed(
          'The stored links are not a JSON object. Nothing was written.',
        );
      }
      await folder.create(recursive: true);
      return BackupFolder(folder, keep: keep).writePages(
        pages,
        createdAt: _clock(),
        device: device,
        appVersion: appVersion,
        articles: articles,
      );
    });
  }

  /// The articles for a backup (GH-41 Decision 15). It makes the mirror
  /// `articles/` of the profile equal to the server, and gives its files.
  ///
  /// A profile that is not signed in, or has no folder, gives none. A
  /// server with no article store gives none. When the server call fails
  /// for another reason, it gives the files of the last update, so a
  /// backup still has the articles that the device has.
  Future<List<BackupArticle>> backupArticles() async {
    final folder = this.folder;
    if (folder == null) return const [];
    final session = await _session();
    if (session == null) return const [];
    final mirror = ArticleMirror(Directory('${folder.path}/articles'));
    final api = open(session.serverUrl, credentials);
    try {
      await mirror.update(api.articles);
    } on ArticlesUnsupported {
      return const [];
    } on Object {
      // The files of the last update stay.
    } finally {
      api.close();
    }
    return mirror.articles();
  }

  /// Reads the backup folder [backup] and the account, and plans the
  /// restore (GH72-AC2). It writes nothing.
  ///
  /// Throws [NoBackupHere], [BackupDamaged], [NotSignedInException], or
  /// the error of the server call.
  Future<RestorePlan> planRestoreFrom(Directory backup) async {
    final read = await readBackup(backup);
    final session = await _session();
    if (session == null) throw const NotSignedInException();
    final api = open(session.serverUrl, credentials);
    try {
      return await readAccountAndPlan(
        api.backend,
        read.records,
        now: _clock(),
        articles: read.articles,
        store: api.articles,
        readText: read.readText,
      );
    } finally {
      api.close();
    }
  }

  /// Writes [plan] to the account, then syncs (GH72-AC6).
  ///
  /// Throws [NotSignedInException] or the error of the server call.
  Future<RestoreResult> applyRestorePlan(RestorePlan plan) async {
    final session = await _session();
    if (session == null) throw const NotSignedInException();
    final api = open(session.serverUrl, credentials);
    final RestoreResult result;
    try {
      result = await applyRestore(api.backend, plan, store: api.articles);
    } finally {
      api.close();
    }
    await sync();
    return result;
  }

  /// Sends the queue and pulls the changes of other clients (GH34-AC11).
  /// Returns null when the profile is not signed in. After a `429` it
  /// tries up to [tries] times in all (GH34-AC12). Never throws for a
  /// network or server error.
  Future<SyncOutcome?> sync({int tries = 3}) async {
    final session = await _session();
    if (session == null) return null;
    final api = open(session.serverUrl, credentials);
    try {
      return await links.run(
        serverUrl: session.serverUrl,
        backend: api.backend,
        putAttributes: api.putAttributes,
        tries: tries,
      );
    } finally {
      api.close();
    }
  }
}

/// A short mark of [credential] for a file: see [AtodeService.openApi].
String credentialMark(DeviceCredential credential) =>
    credential.sessionId?.substring(0, 8) ??
    sha256.convert(utf8.encode(credential.token)).toString().substring(0, 8);
