import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'atode_api.dart';
import 'atode_service.dart';
import 'cli/cli_io.dart';
import 'import/goodlinks/goodlinks_cli.dart' show GoodLinksOutput;
import 'sign_in/browser_sign_in.dart';
import 'store/file_storage_area.dart';
import 'store/profile.dart';
import 'vault/token_vault.dart';

/// The [AtodeService] of the profile [name] on this computer: its folder,
/// its file lock, and the vault of the operating system, with `ATODE_TOKEN`
/// in front (GH34-AC7).
///
/// Throws [FormatException] for a name that is not a profile name, and
/// [VaultException] on a system with no vault when `ATODE_TOKEN` is not
/// set. With [build], each pull sends it in place of the build of the CLI
/// (GH77-AC27); the desktop app gives its own.
AtodeService openProfileService(
  String name, {
  Map<String, String>? environment,
  TokenVault? vault,
  String? build,
}) {
  final variables = environment ?? Platform.environment;
  final profile = Profile.resolve(
    name: name,
    environment: variables,
    operatingSystem: Platform.operatingSystem,
  );
  return AtodeService(
    profile: profile.name,
    area: FileStorageArea(profile.folder),
    folder: profile.folder,
    vault: EnvironmentVault(
      variables,
      vault ?? _vaultOrNone(Platform.operatingSystem),
    ),
    lock: ProfileLock(profile.folder),
    open: build == null
        ? openServerpodApi
        : (serverUrl, credentials) =>
              openServerpodApi(serverUrl, credentials, build: build),
  );
}

TokenVault _vaultOrNone(String operatingSystem) {
  try {
    return platformVault(operatingSystem);
  } on VaultException catch (error) {
    return _NoVault(error.message);
  }
}

/// The vault of a system that has none: it holds no token and stores none.
final class _NoVault implements TokenVault {
  const _NoVault(this._message);

  final String _message;

  @override
  String get description => 'no token store';

  @override
  Future<String?> read(String profile) async => null;

  @override
  Future<void> write(String profile, String token) =>
      throw VaultException(_message);

  @override
  Future<bool> delete(String profile) async => false;
}

/// The [CliIo] of this process: its standard streams, its environment, and
/// `open` or `xdg-open` for the browser.
CliIo systemIo() => CliIo(
  out: stdout,
  err: stderr,
  readSecret: _readSecret,
  environment: Platform.environment,
  openUrl: _openUrl,
  readLine: _readLine,
  runProgram: runProgram,
  fileExists: (path) => File(path).existsSync(),
  operatingSystem: Platform.operatingSystem,
  watchInterrupts: () => ProcessSignal.sigint.watch().map((_) {}),
  postForm: postForm,
  listenLoopback: listenLoopback,
  hostName: _hostName(),
  input: stdin,
  output: stdout,
);

String _hostName() {
  try {
    return Platform.localHostname;
  } on Object {
    return '';
  }
}

/// Sends [form] to [url] as `application/x-www-form-urlencoded`, for the
/// token and revoke routes of the server (#53). It follows no redirect: a
/// form with a code goes to the server that the person named, and to no
/// other.
Future<({int status, String body})> postForm(
  Uri url,
  Map<String, String> form, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.postUrl(url);
    request
      ..followRedirects = false
      ..headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      )
      ..write(Uri(queryParameters: form).query);
    final response = await request.close().timeout(timeout);
    final body = await utf8.decoder.bind(response).join().timeout(timeout);
    return (status: response.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}

/// Listens on `127.0.0.1` on a free port (RFC 8252 section 7.3). Only a
/// program on this computer reaches it.
Future<LoopbackListener> listenLoopback() async =>
    _IoLoopback(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

final class _IoLoopback implements LoopbackListener {
  _IoLoopback(this._server);

  final HttpServer _server;

  @override
  int get port => _server.port;

  @override
  late final Stream<LoopbackRequest> requests = _server.map(_IoRequest.new);

  @override
  Future<void> close() => _server.close(force: true);
}

final class _IoRequest implements LoopbackRequest {
  _IoRequest(this._request);

  final HttpRequest _request;

  @override
  Uri get uri => _request.uri;

  @override
  Future<void> answer(int status, String text) async {
    final response = _request.response
      ..statusCode = status
      ..headers.contentType = ContentType('text', 'plain', charset: 'utf-8')
      ..headers.set('cache-control', 'no-store')
      ..headers.set('referrer-policy', 'no-referrer')
      ..write(text);
    await response.close();
  }
}

Future<String?> _readLine(String prompt) async {
  stderr.write(prompt);
  return stdin.readLineSync(encoding: utf8);
}

/// Starts [executable] with [arguments] as a list, with no shell, and
/// returns its output. It kills the process and throws [TimeoutException]
/// when the process does not end in [timeout].
Future<GoodLinksOutput> runProgram(
  String executable,
  List<String> arguments,
  Duration timeout,
) async {
  final process = await Process.start(executable, arguments);
  // Nothing is sent, and a program that waits for input must not hang.
  unawaited(process.stdin.close().catchError((Object _) {}));
  // Bytes are collected at once, so a full pipe never blocks the program,
  // and they are decoded only after the exit, so text that is not UTF-8
  // is an answer that cannot be read and not an error with no handler.
  Future<List<int>> collect(Stream<List<int>> stream) => stream
      .fold(BytesBuilder(copy: false), (builder, chunk) => builder..add(chunk))
      .then((builder) => builder.takeBytes());
  final out = collect(process.stdout);
  final err = collect(process.stderr);
  // A helper that the program started can keep a pipe open after the
  // program ends. The wait for the rest of the output has its own limit.
  const drain = Duration(seconds: 5);
  Future<List<int>> rest(Future<List<int>> bytes) => bytes
      .timeout(drain, onTimeout: () => const [])
      .catchError((Object _) => const <int>[]);
  final int exitCode;
  try {
    exitCode = await process.exitCode.timeout(timeout);
  } on TimeoutException {
    process.kill(ProcessSignal.sigkill);
    await Future.wait([rest(out), rest(err)]);
    rethrow;
  }
  final errors = const Utf8Decoder(allowMalformed: true)
      .convert(await rest(err));
  try {
    return GoodLinksOutput(exitCode, utf8.decode(await rest(out)), errors);
  } on FormatException {
    return GoodLinksOutput(exitCode, '', errors);
  }
}

/// Reads one line. At a terminal it turns the echo off, so the token does
/// not stay on the screen, and prints [prompt] on standard error.
Future<String?> _readSecret(String prompt) async {
  var echo = true;
  var atTerminal = false;
  if (stdin.hasTerminal) {
    try {
      echo = stdin.echoMode;
      stdin.echoMode = false;
      atTerminal = true;
    } on StdinException {
      // Dart also counts /dev/null as a terminal. It has no echo to turn
      // off, and nobody is there to read a prompt.
    }
  }
  if (!atTerminal) return stdin.readLineSync(encoding: utf8);
  stderr.write(prompt);
  try {
    return stdin.readLineSync(encoding: utf8);
  } finally {
    stdin.echoMode = echo;
    stderr.writeln();
  }
}

/// Opens [url] with the opener of the system. The URL is one argument, with
/// no shell, and a saved URL is always http or https.
Future<void> _openUrl(String url) async {
  final scheme = Uri.parse(url).scheme;
  if (scheme != 'http' && scheme != 'https') {
    throw ArgumentError.value(url, 'url', 'is not an http or https URL');
  }
  final opener = Platform.isMacOS ? 'open' : 'xdg-open';
  final result = await Process.run(opener, [url]);
  if (result.exitCode != 0) {
    throw ProcessException(opener, const [], 'failed', result.exitCode);
  }
}
