import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart'
    show
        LinkQuery,
        ArticleResult,
        AttributesResult,
        BackupReportData,
        CredentialStore,
        DeviceCredential,
        InvalidSaveRequest,
        LinkQuotaExceeded,
        ServerpodClientUnknownHttpException;
import 'package:atode_backup/atode_backup.dart'
    show
        ArticleHash,
        ArticleHashPage,
        ArticlePutResult,
        ArticleStore,
        ArticleText,
        ArticlesUnsupported;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../sync/fake_server.dart';
import '../sync/fake_storage_area.dart';

/// A synthetic token. No server knows it.
const token = 'atode_synthetic-test-token-0123456789abcdef';

/// The fake server behind a token check and a network switch.
final class _GatedBackend implements SyncBackend {
  _GatedBackend(this._harness, this._store);

  final Harness _harness;
  final CredentialStore _store;

  Future<void> _gate() => _harness.gateStore(_store);

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) async {
    await _gate();
    return _harness.server.pushStates(states);
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    await _gate();
    return _harness.server.pullChanges(cursor);
  }

  @override
  Future<void> push(Iterable<Link> links) => _harness.server.push(links);

  @override
  Future<SyncPage> pull(String? cursor) => _harness.server.pull(cursor);
}

final class _FakeApi implements AtodeApi {
  _FakeApi(this._harness, this._store);

  final Harness _harness;
  final CredentialStore _store;

  @override
  late final SyncBackend backend = _GatedBackend(_harness, _store);

  @override
  Future<void> check() => _harness.gateStore(_store);

  @override
  Future<LinkFindPage> findLinks(LinkQuery query, int limit, String? cursor) =>
      throw UnsupportedError('The CLI does not call link.find.');

  @override
  Future<List<bool>> saveLinks(List<Link> links) async {
    _harness.saveCalls.add(links.length);
    await _harness.gateStore(_store);
    if (_harness.saveFailures.isNotEmpty) {
      throw _harness.saveFailures.removeAt(0);
    }
    if (links.any((link) => _harness.refusedUrls.contains(link.url))) {
      throw InvalidSaveRequest(message: 'Link 0: refused');
    }
    final states = _harness.server.states;
    final fresh = {
      for (final link in links)
        if (!states.containsKey(link.normalizedUrl)) link.normalizedUrl,
    };
    final limit = _harness.linkLimit;
    if (limit != null && states.length + fresh.length > limit) {
      throw LinkQuotaExceeded(
        message: 'text that the import must not read',
        limit: limit,
        liveLinks: states.length,
      );
    }
    return [
      for (final link in links)
        () {
          if (states.containsKey(link.normalizedUrl)) return false;
          _harness.server.put(LinkState.created(link));
          return true;
        }(),
    ];
  }

  @override
  Future<void> reportBackup(BackupReportData report) async {
    await _harness.gateStore(_store);
    _harness.backupReports.add(report);
  }

  @override
  late final ArticleStore articles = _FakeArticles(_harness, _store);

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) async {
    await _harness.gateStore(_store);
    // A server before the article endpoint answers 404 (server 0.14.0).
    if (_harness.articlesMissing) {
      throw ServerpodClientUnknownHttpException('Endpoint not found', 404);
    }
    final states = _harness.server.states;
    return [
      for (final write in writes)
        () {
          final state = states[write.normalizedUrl];
          if (state == null || state.isDeleted) return ArticleResult.notFound;
          final old = _harness.articles[write.normalizedUrl];
          if (old == write.markdown) return ArticleResult.unchanged;
          _harness.articles[write.normalizedUrl] = write.markdown;
          return ArticleResult.stored;
        }(),
    ];
  }

  @override
  Future<Set<String>> liveLinkUrls() async {
    await _harness.gateStore(_store);
    return {
      for (final state in _harness.server.states.values)
        if (!state.isDeleted) state.key,
    };
  }

  @override
  Future<String?> readArticle(String normalizedUrl) async {
    await _harness.gateStore(_store);
    _harness.articleReads.add(normalizedUrl);
    if (_harness.articlesMissing) {
      throw ServerpodClientUnknownHttpException('Endpoint not found', 404);
    }
    if (_harness.articleFailures.isNotEmpty) {
      throw _harness.articleFailures.removeAt(0);
    }
    final state = _harness.server.states[normalizedUrl];
    if (state == null || state.isDeleted) return null;
    return _harness.articles[normalizedUrl];
  }

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) async {
    await _harness.gateStore(_store);
    _harness.attributeCalls.add(writes.length);
    final states = _harness.server.states;
    return [
      for (final write in writes)
        () {
          final state = states[write.normalizedUrl];
          if (state == null || state.isDeleted) {
            return AttributesResult.notFound;
          }
          final value = {...write.value, 'source': namespace};
          final old = state.link.customAttributes[namespace];
          if (old is Map<String, Object?> &&
              sameCustomAttributes({...old}..remove('importedAt'), value)) {
            return AttributesResult.unchanged;
          }
          _harness.server.put(
            state.copyWith(
              link: state.link.copyWith(
                customAttributes: {
                  ...state.link.customAttributes,
                  namespace: {
                    ...value,
                    'importedAt': '2026-12-14T00:00:00.000Z',
                  },
                },
              ),
              attributesChangedAt: DateTime.utc(2026, 12, 14),
            ),
          );
          return AttributesResult.updated;
        }(),
    ];
  }

  @override
  void close() => _harness.closed++;
}

/// Runs `atode` commands in this process, with a fake server, a vault in
/// memory, and a store in memory for each profile.
/// The vault of the harness, which stops answering on request.
final class _HarnessVault implements TokenVault {
  _HarnessVault(this._harness);

  final Harness _harness;

  void _check() {
    if (_harness.vaultFails) {
      throw const VaultException('The token store did not answer.');
    }
  }

  @override
  String get description => _harness.vault.description;

  @override
  Future<String?> read(String profile) async {
    _check();
    return _harness.vault.read(profile);
  }

  @override
  Future<void> write(String profile, String token) async {
    _check();
    return _harness.vault.write(profile, token);
  }

  @override
  Future<bool> delete(String profile) async {
    _check();
    return _harness.vault.delete(profile);
  }
}

final class _HarnessRequest implements LoopbackRequest {
  _HarnessRequest(this.uri);

  @override
  final Uri uri;

  @override
  Future<void> answer(int status, String text) async {}
}

final class _HarnessListener implements LoopbackListener {
  final controller = StreamController<LoopbackRequest>();

  @override
  int get port => 49152;

  @override
  Stream<LoopbackRequest> get requests => controller.stream;

  @override
  Future<void> close() => controller.close();
}

final class Harness {
  /// Call it in `setUp` or in a test: it deletes its folders at the end.
  Harness() {
    addTearDown(dispose);
  }

  _HarnessListener? _listener;

  final server = FakeServer();
  final vault = MemoryVault();
  final areas = <String, FakeStorageArea>{};
  final environment = <String, String>{};
  final opened = <String>[];
  final opens = <String>[];
  final waits = <Duration>[];
  var out = StringBuffer();
  var err = StringBuffer();
  var now = DateTime.utc(2026, 12, 9, 12);
  var closed = 0;

  /// The browser of the person, for `atode login` with no `--token`
  /// (#53). It gets the sign-in page, and answers with the callback that
  /// the CLI then reads. Null means that no browser comes back.
  String? Function(Uri authorize)? browser = _allow;

  /// The refresh token that the fake token route gives.
  static final handoffRefresh = 'atode_rt_${'f' * 32}${'h' * 43}';

  /// The forms that the CLI posted to the server, with their paths.
  final posts = <(String, Map<String, String>)>[];

  /// The status of the fake token and revoke routes.
  var postStatus = 200;

  static String? _allow(Uri authorize) => Uri(
    path: '/callback',
    queryParameters: {
      'code': 'synthetic-code',
      'state': authorize.queryParameters['state']!,
      'iss': authorize.origin,
    },
  ).toString();

  /// Sends the answer of the browser for the sign-in page [authorize] to
  /// the listener, as a person does after `login --no-browser`.
  void answerLogin(Uri authorize) =>
      _listener!.controller.add(_HarnessRequest(Uri.parse(_allow(authorize)!)));

  Future<({int status, String body})> _post(
    Uri url,
    Map<String, String> form,
  ) async {
    posts.add((url.path, form));
    if (!reachable) throw StateError('no network');
    if (postStatus != 200) return (status: postStatus, body: '{}');
    if (url.path == '/oauth/revoke') return (status: 200, body: '{}');
    // The fake server knows this sign-in from now on.
    tradedTokens.add(handoffRefresh);
    return (
      status: 200,
      body: jsonEncode({
        'access_token': 'atode_at_${'b' * 43}',
        'refresh_token': handoffRefresh,
        'token_type': 'Bearer',
        'expires_in': 3600,
        'account_name': 'Ada',
      }),
    );
  }

  /// What the person pastes at the token prompt.
  String? pasted = token;

  /// False when the network is down.
  var reachable = true;

  /// When true, the token store throws, as a locked keyring does.
  var vaultFails = false;

  /// The sizes of the `save` calls of an import.
  final saveCalls = <int>[];

  /// The backup reports that reached the server (GH71-AC15).
  final backupReports = <BackupReportData>[];

  /// The size of each putAttributes call (GH-41).
  final attributeCalls = <int>[];

  /// The article text that the fake server keeps, by key (GH-41 step 3).
  final articles = <String, String>{};

  /// The source of each text in [articles] that a restore wrote.
  final articleSources = <String, String>{};

  /// The size of each batch read of articles for a backup.
  final articleBatches = <int>[];

  /// Whether the fake server has no `article` endpoint, as server 0.14.0.
  var articlesMissing = false;

  /// The keys of each `article.read` call (GH-73 step 3).
  final articleReads = <String>[];

  /// Errors that the next `article.read` calls throw, in order.
  final articleFailures = <Object>[];

  /// What the next `save` calls throw.
  final saveFailures = <Object>[];

  /// A `save` call with one of these URLs is refused.
  final refusedUrls = <String>{};

  /// The link limit of the account, or null for none.
  int? linkLimit;

  /// The name of the operating system that a command sees.
  var operatingSystem = 'macos';

  /// The files that a command finds.
  final files = <String>{};

  /// What starts when a command runs a program.
  RunProgram? program;

  /// The lines that the person types at a question.
  final answers = <String>[];

  /// The questions that a command asked.
  final questions = <String>[];

  /// Each event is one Ctrl-C.
  final interrupts = StreamController<void>.broadcast(sync: true);

  /// The folders of the profiles. [dispose] deletes them.
  late final Directory home = Directory.systemTemp.createTempSync(
    'atode-harness-',
  );
  var _hasHome = false;

  Directory folder(String profile) {
    _hasHome = true;
    return Directory('${home.path}/$profile');
  }

  void dispose() {
    if (_hasHome) home.deleteSync(recursive: true);
  }

  FakeStorageArea area([String profile = 'default']) =>
      areas.putIfAbsent(profile, FakeStorageArea.new);

  void gate(String sent) {
    if (!reachable) throw StateError('no network');
    if (sent != token) {
      throw ServerpodClientUnknownHttpException('Unauthorized', 401);
    }
  }

  /// Whether the fake server trades a pasted token for a device session,
  /// as the real one does through `DeviceAuth` (GH-54). Off by default, so
  /// the vault keeps the pasted token.
  bool trades = false;

  /// The refresh tokens that the fake server gave, newest last.
  final tradedTokens = <String>[];

  /// The call after the next trade fails with this HTTP status, one time.
  int? failsAfterTrade;

  /// The check of the fake server for the credential in [store]. With
  /// [trades], a pasted token in a store that can write becomes a pair
  /// first.
  Future<void> gateStore(CredentialStore store) async {
    final credential = await store.read();
    final sent = credential?.token ?? '';
    if (!reachable) throw StateError('no network');
    if (tradedTokens.isNotEmpty && sent == tradedTokens.last) return;
    gate(sent);
    if (trades && store.canWrite) {
      final refresh =
          'atode_rt_${'0' * 31}${tradedTokens.length + 1}${'r' * 43}';
      tradedTokens.add(refresh);
      await store.write(
        DeviceCredential(
          token: refresh,
          accessToken: 'atode_at_${'a' * 43}',
          accessUntil: now.add(const Duration(hours: 1)),
        ),
      );
      final status = failsAfterTrade;
      if (status != null) {
        failsAfterTrade = null;
        throw ServerpodClientUnknownHttpException('failed', status);
      }
    }
  }

  AtodeService service(String profile) => AtodeService(
    profile: profile,
    area: area(profile),
    vault: EnvironmentVault(environment, _HarnessVault(this)),
    folder: folder(profile),
    open: (serverUrl, credentials) {
      opens.add(serverUrl);
      return _FakeApi(this, credentials);
    },
    clock: () => now,
    random: Random(34),
    delay: (wait) async => waits.add(wait),
  );

  /// Runs one command and returns its exit code. Fails when any output
  /// holds a token (GH34-AC6).
  Future<int> run(List<String> arguments) async {
    out = StringBuffer();
    err = StringBuffer();
    final code = await runAtode(
      arguments,
      io: CliIo(
        out: out,
        err: err,
        readSecret: (prompt) async => pasted,
        environment: environment,
        openUrl: (url) async {
          opened.add(url);
          final listener = _listener;
          if (listener == null || !url.contains('/oauth/authorize')) return;
          final answer = browser?.call(Uri.parse(url));
          if (answer != null) {
            listener.controller.add(_HarnessRequest(Uri.parse(answer)));
          }
        },
        postForm: _post,
        listenLoopback: () async => _listener = _HarnessListener(),
        hostName: 'test-host',
        clock: () => now,
        readLine: (prompt) async {
          questions.add(prompt);
          return answers.isEmpty ? null : answers.removeAt(0);
        },
        runProgram: (executable, arguments, timeout) =>
            program!(executable, arguments, timeout),
        fileExists: files.contains,
        operatingSystem: operatingSystem,
        delay: (wait) async {
          waits.add(wait);
          now = now.add(wait);
        },
        random: Random(39),
        watchInterrupts: () => interrupts.stream,
      ),
      services: service,
    );
    for (final text in ['$out', '$err']) {
      expect(text, isNot(contains(token)), reason: 'output holds the token');
      final stored = await vault.read('default');
      if (stored != null) expect(text, isNot(contains(stored)));
    }
    return code;
  }

  /// The one JSON document on standard output.
  Map<String, Object?> get json => jsonDecode('$out') as Map<String, Object?>;

  /// The one JSON document on standard error.
  Map<String, Object?> get errorJson =>
      jsonDecode('$err') as Map<String, Object?>;

  /// Signs in the default profile.
  Future<void> signIn() async {
    expect(await run(['login', '--token']), 0, reason: '$err');
  }
}

/// The article store of the fake server: [Harness.articles] with the
/// source of each text in [Harness.articleSources] (GH-41 step 3).
final class _FakeArticles implements ArticleStore {
  _FakeArticles(this._harness, this._store);

  final Harness _harness;
  final CredentialStore _store;

  Future<void> _gate() async {
    await _harness.gateStore(_store);
    if (_harness.articlesMissing) throw const ArticlesUnsupported();
  }

  @override
  Future<ArticleHashPage> articleHashes(String after, int limit) async {
    await _gate();
    final keys =
        _harness.articles.keys.where((key) => key.compareTo(after) > 0).toList()
          ..sort();
    return ArticleHashPage([
      for (final key in keys.take(limit))
        ArticleHash(
          key,
          sha256.convert(utf8.encode(_harness.articles[key]!)).toString(),
          utf8.encode(_harness.articles[key]!).length,
        ),
    ], hasMore: keys.length > limit);
  }

  @override
  Future<List<ArticleText>> readArticles(List<String> normalizedUrls) async {
    await _gate();
    _harness.articleBatches.add(normalizedUrls.length);
    return [
      for (final key in normalizedUrls)
        if (_harness.articles[key] case final text?)
          ArticleText(key, _harness.articleSources[key] ?? 'goodlinks', text),
    ];
  }

  @override
  Future<List<ArticlePutResult>> putArticles(
    List<ArticleText> articles, {
    required bool onlyIfMissing,
  }) async {
    await _gate();
    final states = _harness.server.states;
    return [
      for (final article in articles)
        () {
          final state = states[article.normalizedUrl];
          if (state == null || state.isDeleted) {
            return ArticlePutResult.notFound;
          }
          final old = _harness.articles[article.normalizedUrl];
          if (old == article.markdown) return ArticlePutResult.unchanged;
          if (old != null && onlyIfMissing) return ArticlePutResult.kept;
          _harness.articles[article.normalizedUrl] = article.markdown;
          _harness.articleSources[article.normalizedUrl] = article.source;
          return ArticlePutResult.stored;
        }(),
    ];
  }
}
