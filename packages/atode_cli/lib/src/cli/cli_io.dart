import 'dart:async';
import 'dart:math';

import 'package:atode_client/atode_client.dart' show PostForm;

import '../import/goodlinks/goodlinks_cli.dart' show GoodLinksOutput;
import '../sign_in/browser_sign_in.dart' show LoopbackListener;

/// Starts a program with [arguments] as a list, with no shell. It stops
/// the program and throws [TimeoutException] after [timeout].
typedef RunProgram = Future<GoodLinksOutput> Function(
  String executable,
  List<String> arguments,
  Duration timeout,
);

/// What a command reads and writes. `systemIo` gives the real one; tests
/// give buffers.
final class CliIo {
  CliIo({
    required this.out,
    required this.err,
    required this.readSecret,
    required this.environment,
    Future<void> Function(String url)? openUrl,
    this.input,
    this.output,
    DateTime Function()? clock,
    this.readLine = _noLine,
    this.runProgram = _noProgram,
    this.fileExists = _noFile,
    this.operatingSystem = '',
    this.delay = Future<void>.delayed,
    this.watchInterrupts = _noInterrupts,
    this.postForm = _noPost,
    this.listenLoopback = _noLoopback,
    this.hostName = '',
    Random? random,
  }) : openUrl = openUrl ?? _noBrowser,
       clock = clock ?? DateTime.now,
       random = random ?? Random();

  /// Standard output: the result of a command.
  final StringSink out;

  /// Standard error: errors and notes.
  final StringSink err;

  /// Reads one secret line from standard input, after [prompt] when a
  /// person is at the terminal. Returns null when there is no input.
  final Future<String?> Function(String prompt) readSecret;

  /// The environment variables.
  final Map<String, String> environment;

  /// Standard input and standard output as bytes, for `atode mcp serve`,
  /// which speaks a protocol on them. Null when the program has none.
  final Stream<List<int>>? input;
  final StreamSink<List<int>>? output;

  /// Opens [url] in the browser of the person.
  final Future<void> Function(String url) openUrl;

  final DateTime Function() clock;

  /// Reads one line from standard input after [prompt] on standard error.
  /// Returns null when there is no input.
  final Future<String?> Function(String prompt) readLine;

  /// Starts another program, such as the `goodlinks` CLI.
  final RunProgram runProgram;

  /// Whether a file is at a path.
  final bool Function(String path) fileExists;

  /// The name of the operating system, as `Platform.operatingSystem`.
  final String operatingSystem;

  /// Waits. A test gives a function that returns at once.
  final Future<void> Function(Duration wait) delay;

  /// The source of the random waits.
  final Random random;

  /// Starts to listen for Ctrl-C, and gives one event for each. Only a
  /// long command calls it: while a program listens, Ctrl-C does not end
  /// it.
  final Stream<void> Function() watchInterrupts;

  /// Sends a form to the server, for the code exchange and the sign-out
  /// of the browser sign-in (#53).
  final PostForm postForm;

  /// Listens on `127.0.0.1` on a free port, for the redirect of the
  /// browser sign-in (GH34-AC3).
  final Future<LoopbackListener> Function() listenLoopback;

  /// The name of this computer, for the device list. It can be empty.
  final String hostName;

  static Future<({int status, String body})> _noPost(
    Uri url,
    Map<String, String> form,
  ) => throw UnsupportedError('This system cannot call the server.');

  static Future<LoopbackListener> _noLoopback() =>
      throw UnsupportedError('This system cannot listen on a port.');

  static Future<String?> _noLine(String prompt) async => null;

  static Future<GoodLinksOutput> _noProgram(
    String executable,
    List<String> arguments,
    Duration timeout,
  ) => throw UnsupportedError('This system cannot start a program.');

  static bool _noFile(String path) => false;

  static Stream<void> _noInterrupts() => const Stream.empty();

  static Future<void> _noBrowser(String url) =>
      throw UnsupportedError('This system cannot open a browser.');
}
