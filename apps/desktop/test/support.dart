import 'dart:async';
import 'dart:io';

import 'package:atode_backup/atode_backup.dart'
    show
        ArticleHashPage,
        ArticlePutResult,
        ArticleStore,
        ArticleText,
        ArticlesUnsupported;
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/backup.dart';
import 'package:atode_desktop/src/desktop_controller.dart';
import 'package:atode_desktop/src/mcp_control.dart';
import 'package:atode_desktop/src/sync_scheduler.dart';
import 'package:atode_sync/atode_sync.dart';

import 'fake_timers.dart';

const fakeToken = 'atode_test_fake-token-0123456789abcdefghij';
const serverUrl = 'https://atode.example/';

/// A [StorageArea] in memory that keeps values as JSON text, as the file
/// area does, so a test can read every byte the app stored.
final class MemoryArea implements KeyedStorageArea {
  final values = <String, Object?>{};

  @override
  Future<Object?> get(String key) async => values[key];

  @override
  Future<void> set(String key, Object? value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) async => {
    for (final key in keys)
      if (values[key] != null) key: values[key],
  };

  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) async => {
    for (final entry in values.entries)
      if (entry.key.startsWith(prefix)) entry.key: entry.value,
  };

  @override
  Future<void> setMany(Map<String, Object?> items) async =>
      values.addAll(items);

  @override
  Future<void> removeMany(Iterable<String> keys) async =>
      keys.forEach(values.remove);
}

/// A vault in memory. With [missing], it acts as a Linux system with no
/// Secret Service.
final class TestVault implements TokenVault {
  TestVault({this.missing = false});

  final bool missing;
  final tokens = <String, String>{};

  @override
  String get description => 'the test vault';

  /// When true, a read fails as a locked Keychain does.
  var locked = false;

  @override
  Future<String?> read(String profile) async {
    if (locked) {
      throw const VaultException('The macOS Keychain is locked.');
    }
    return tokens[profile];
  }

  @override
  Future<void> write(String profile, String token) async {
    if (missing) {
      throw const VaultException(
        'Cannot store the token: no Secret Service answered. Start a '
        'keyring, such as GNOME Keyring.',
      );
    }
    tokens[profile] = token;
  }

  @override
  Future<bool> delete(String profile) async => tokens.remove(profile) != null;
}

/// A server in memory that merges states as the real one does. With
/// [offline], every call fails as with no network.
final class FakeServer implements SyncBackend {
  /// The article text of each normalized URL (GH-73 step 3).
  final articles = <String, String>{};

  /// The key of each `article.read` call.
  final articleReads = <String>[];

  /// Errors that the next `article.read` calls throw, in order.
  final articleFailures = <Object>[];

  /// While not null, each `article.read` call waits for it.
  Completer<void>? articleGate;

  final states = <String, LinkState>{};

  /// The backup reports that reached the server (GH71-AC15).
  final backupReports = <BackupReportData>[];

  /// Each `link.find` call (GH-97).
  final findCalls = <({LinkQuery query, int limit, String? cursor})>[];

  /// The `link.find` of the server, with a part of its rules: the words in
  /// the title or URL, the state, and the tags. The cursor is an offset.
  LinkFindPage find(LinkQuery query, int limit, String? cursor) {
    findCalls.add((query: query, limit: limit, cursor: cursor));
    if (offline) throw const SocketException('offline');
    final words = [
      for (final word in (query.text ?? '').toLowerCase().split(' '))
        if (word.isNotEmpty) word,
    ];
    final matches = [
      for (final state in states.values)
        if (!state.isDeleted &&
            words.every(
              '${state.link.title} ${state.link.url}'.toLowerCase().contains,
            ) &&
            (query.archived == null ||
                state.link.isArchived == query.archived) &&
            (query.read == null || state.link.isRead == query.read) &&
            (query.tags ?? const []).every(state.link.tags.contains))
          state.link,
    ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    final from = cursor == null ? 0 : int.parse(cursor);
    return LinkFindPage(
      links: matches.skip(from).take(limit).toList(),
      cursor: from + limit < matches.length ? '${from + limit}' : null,
    );
  }

  final log = <String>[];
  var offline = false;
  var calls = 0;

  /// When true, the server is older than 0.13.0 and does not know
  /// `putAttributes` (GH73-AC20).
  var attributesUnknown = false;

  /// The size of each `putAttributes` call that the server took.
  final attributeCalls = <int>[];

  void put(LinkState state) {
    final stored = states[state.key];
    states[state.key] = stored == null ? state : mergeLinkStates(stored, state);
    log.add(state.key);
  }

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> incoming) async {
    calls++;
    if (offline) throw const SocketException('offline');
    return [
      for (final state in incoming.toList())
        () {
          put(state);
          return states[state.key]!;
        }(),
    ];
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    calls++;
    if (offline) throw const SocketException('offline');
    final from = cursor == null ? 0 : int.parse(cursor);
    return StatePage(
      states: [
        for (final key in <String>{...log.skip(from)}) states[key]!,
      ],
      cursor: '${log.length}',
      hasMore: false,
    );
  }

  @override
  Future<void> push(Iterable<Object?> links) => throw UnsupportedError('push');

  @override
  Future<SyncPage> pull(String? cursor) => throw UnsupportedError('pull');
}

final class FakeApi implements AtodeApi {
  FakeApi(this.server);

  final FakeServer server;

  @override
  SyncBackend get backend => server;

  @override
  Future<void> check() async {
    if (server.offline) throw const SocketException('offline');
  }

  @override
  Future<LinkFindPage> findLinks(
    LinkQuery query,
    int limit,
    String? cursor,
  ) async => server.find(query, limit, cursor);

  @override
  Future<List<bool>> saveLinks(List<Link> links) =>
      throw UnsupportedError('save');

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) async {
    server.calls++;
    if (server.offline) throw const SocketException('offline');
    if (server.attributesUnknown) {
      // What Serverpod answers for a method that it does not know.
      throw ServerpodClientUnknownHttpException(
        'Bad request: Method not found in endpoint',
        400,
      );
    }
    server.attributeCalls.add(writes.length);
    return [
      for (final write in writes)
        () {
          final state = server.states[write.normalizedUrl];
          if (state == null || state.isDeleted) {
            return AttributesResult.notFound;
          }
          server.states[write.normalizedUrl] = state.copyWith(
            link: state.link.copyWith(
              customAttributes: {
                ...state.link.customAttributes,
                namespace: {...write.value, 'source': namespace},
              },
            ),
            attributesChangedAt: DateTime.utc(2026, 12, 12, 9, 30),
          );
          server.log.add(write.normalizedUrl);
          return AttributesResult.updated;
        }(),
    ];
  }

  @override
  Future<Set<String>> liveLinkUrls() =>
      throw UnsupportedError('The desktop app does not list link URLs.');

  @override
  Future<String?> readArticle(String normalizedUrl) async {
    server.articleReads.add(normalizedUrl);
    final gate = server.articleGate;
    if (gate != null) await gate.future;
    if (server.offline) throw const SocketException('offline');
    if (server.articleFailures.isNotEmpty) {
      throw server.articleFailures.removeAt(0);
    }
    final state = server.states[normalizedUrl];
    if (state == null || state.isDeleted) return null;
    return server.articles[normalizedUrl];
  }

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) => throw UnsupportedError('The desktop app does not import articles.');

  /// The fake server has no article store, as server 0.14.0.
  @override
  ArticleStore get articles => const _NoArticles();

  @override
  Future<void> reportBackup(BackupReportData report) async {
    if (server.offline) throw const SocketException('offline');
    server.backupReports.add(report);
  }

  @override
  void close() {}
}

/// A sign-in that gives a fixed credential, or fails with [failure].
final class FakeSignIn implements SignIn {
  FakeSignIn({this.failure});

  final SignInException? failure;
  final servers = <String>[];

  @override
  Future<SignedIn> signIn(String serverUrl) async {
    servers.add(serverUrl);
    final failure = this.failure;
    if (failure != null) throw failure;
    return SignedIn(
      serverUrl: serverUrl,
      credential: DeviceCredential(token: fakeToken),
    );
  }
}

/// The MCP control of a test: the switch in a memory area, and a fake
/// bundled binary.
final class FakeMcp implements McpControl {
  final area = MemoryArea();
  var signedIn = false;
  var signIns = 0;

  @override
  String get setupLine =>
      'claude mcp add atode -- "/Applications/Atode.app/Contents/Resources/bin/atode" mcp serve';

  @override
  Future<bool> enabled() => ProfileSettings(area).mcpEnabled();

  @override
  Future<void> setEnabled(bool on) => ProfileSettings(area).setMcpEnabled(on);

  @override
  Future<McpStatus> status() async => McpStatus(
    available: true,
    signedIn: signedIn,
    serverUrl: signedIn ? serverUrl : null,
  );

  @override
  Future<String?> signIn(String serverUrl) async {
    signIns++;
    signedIn = true;
    return null;
  }
}

/// Everything one test needs: a service on memory, a fake server, and the
/// controller on fake timers.
final class TestApp {
  TestApp({
    TestVault? vault,
    this.signIn,
    bool backup = false,
    this.backupPlace,
  }) : vault = vault ?? TestVault() {
    service = AtodeService(
      profile: 'desktop',
      area: area,
      vault: this.vault,
      open: (url, credentials) => FakeApi(server),
      clock: () => DateTime.utc(2026, 12, 12, 9),
    );
    controller = DesktopController(
      service: service,
      browserSignIn: () => signIn ?? FakeSignIn(),
      tokenSignIn: (token) {
        tokenSignIns.add(token);
        return FakeSignIn();
      },
      mcp: mcp,
      post: (url, form) {
        posts.add((url, form));
        return answerPost();
      },
      scheduler: (sync) => SyncScheduler(sync: sync, startTimer: timers.start),
      backup: backup
          ? (sync, report) => DesktopBackup(
              area: area,
              place: backupPlace,
              device: 'desktop-macos',
              sync: sync,
              report: report,
              clock: () => DateTime.utc(2026, 12, 14, 21),
              startTimer: timers.start,
            )
          : null,
      defaultServerUrl: serverUrl,
      pickFolder: (prompt) async {
        pickFolderCalls++;
        pickFolderPrompts.add(prompt);
        return pickedFolder;
      },
    );
  }

  /// The forms that the app sent to the server, with their addresses.
  final posts = <(Uri, Map<String, String>)>[];

  /// The answer to each form.
  Future<({int status, String body})> Function() answerPost = () async =>
      (status: 200, body: '{}');

  /// The folder that "Open a backup folder…" gives, or null for Cancel.
  String? pickedFolder;
  var pickFolderCalls = 0;

  /// The prompt of each folder picker.
  final pickFolderPrompts = <String>[];

  final area = MemoryArea();
  final TestVault vault;

  /// The backup folder, or null for a Mac with iCloud Drive off.
  final Directory? backupPlace;
  final server = FakeServer();
  final timers = FakeTimers();
  final mcp = FakeMcp();
  final SignIn? signIn;
  final tokenSignIns = <String>[];
  late final AtodeService service;
  late final DesktopController controller;

  /// Signs the profile in, as an earlier start of the app did.
  Future<void> signInBefore() async {
    vault.tokens['desktop'] = DeviceCredential(token: fakeToken).encode();
    await service.settings.setServerUrl(serverUrl);
  }
}

/// An article store that answers as a server before GH-41 step 3.
final class _NoArticles implements ArticleStore {
  const _NoArticles();

  @override
  Future<ArticleHashPage> articleHashes(String after, int limit) =>
      throw const ArticlesUnsupported();

  @override
  Future<List<ArticleText>> readArticles(List<String> normalizedUrls) =>
      throw const ArticlesUnsupported();

  @override
  Future<List<ArticlePutResult>> putArticles(
    List<ArticleText> articles, {
    required bool onlyIfMissing,
  }) => throw const ArticlesUnsupported();
}
