import 'dart:convert';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show ServerpodClientException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import '../sync/fake_server.dart';
import '../sync/fake_storage_area.dart';

/// A synthetic token. No server knows it.
const token = 'atode_synthetic-test-token-0123456789abcdef';

/// The fake server behind a token check and a network switch.
final class _GatedBackend implements SyncBackend {
  _GatedBackend(this._harness, this._token);

  final Harness _harness;
  final String _token;

  void _gate() => _harness.gate(_token);

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) async {
    _gate();
    return _harness.server.pushStates(states);
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    _gate();
    return _harness.server.pullChanges(cursor);
  }

  @override
  Future<void> push(Iterable<Link> links) => _harness.server.push(links);

  @override
  Future<SyncPage> pull(String? cursor) => _harness.server.pull(cursor);
}

final class _FakeApi implements AtodeApi {
  _FakeApi(this._harness, this._token);

  final Harness _harness;
  final String _token;

  @override
  late final SyncBackend backend = _GatedBackend(_harness, _token);

  @override
  Future<void> check() async => _harness.gate(_token);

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

final class Harness {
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

  /// What the person pastes at the token prompt.
  String? pasted = token;

  /// False when the network is down.
  var reachable = true;

  /// When true, the token store throws, as a locked keyring does.
  var vaultFails = false;

  FakeStorageArea area([String profile = 'default']) =>
      areas.putIfAbsent(profile, FakeStorageArea.new);

  void gate(String sent) {
    if (!reachable) throw StateError('no network');
    if (sent != token) {
      throw const ServerpodClientException('Unauthorized', 401);
    }
  }

  AtodeService service(String profile) => AtodeService(
    profile: profile,
    area: area(profile),
    vault: EnvironmentVault(environment, _HarnessVault(this)),
    open: (serverUrl, token) {
      opens.add(serverUrl);
      return _FakeApi(this, token);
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
        openUrl: (url) async => opened.add(url),
        clock: () => now,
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
