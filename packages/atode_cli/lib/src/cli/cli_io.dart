/// What a command reads and writes. `systemIo` gives the real one; tests
/// give buffers.
final class CliIo {
  CliIo({
    required this.out,
    required this.err,
    required this.readSecret,
    required this.environment,
    Future<void> Function(String url)? openUrl,
    DateTime Function()? clock,
  }) : openUrl = openUrl ?? _noBrowser,
       clock = clock ?? DateTime.now;

  /// Standard output: the result of a command.
  final StringSink out;

  /// Standard error: errors and notes.
  final StringSink err;

  /// Reads one secret line from standard input, after [prompt] when a
  /// person is at the terminal. Returns null when there is no input.
  final Future<String?> Function(String prompt) readSecret;

  /// The environment variables.
  final Map<String, String> environment;

  /// Opens [url] in the browser of the person.
  final Future<void> Function(String url) openUrl;

  final DateTime Function() clock;

  static Future<void> _noBrowser(String url) =>
      throw UnsupportedError('This system cannot open a browser.');
}
