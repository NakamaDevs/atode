import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The variable that turns mirror mode on (GH-86 decision 4).
const mirrorVariable = 'ATODE_MIRROR';

/// Whether [environment] turns mirror mode on: `true` turns it on, no
/// value or `false` leaves it off. Another value stops the start, so a
/// typing error does not start a mirror as a main server.
bool readMirrorMode(Map<String, String> environment) {
  final value = environment[mirrorVariable]?.trim().toLowerCase() ?? '';
  return switch (value) {
    '' || 'false' => false,
    'true' => true,
    _ => throw FormatException(
      '$mirrorVariable must be true or false, not "$value".',
    ),
  };
}

/// The query of [MirrorState.fromRow]. It reads only the recovery
/// functions and `pg_stat_wal_receiver`, which are empty on a main server.
const mirrorStateQuery =
    'SELECT pg_is_in_recovery(), '
    '(SELECT status FROM pg_stat_wal_receiver LIMIT 1), '
    'EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp()))::text, '
    'pg_wal_lsn_diff(pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn())'
    '::bigint';

/// The replication state of the database of a mirror (GH86-AC2).
final class MirrorState {
  const MirrorState({
    required this.inRecovery,
    this.receiver,
    this.replayDelaySeconds,
    this.unappliedBytes,
  });

  /// The state of one row of [mirrorStateQuery].
  factory MirrorState.fromRow(List<Object?> row) => MirrorState(
    inRecovery: row[0]! as bool,
    receiver: row[1] as String?,
    replayDelaySeconds: switch (row[2]) {
      final num value => value.toDouble(),
      final String value => double.parse(value),
      _ => null,
    },
    unappliedBytes: (row[3] as num?)?.toInt(),
  );

  /// Whether the database is a standby that follows the main server.
  final bool inRecovery;

  /// The status of the WAL receiver, such as `streaming`, or null when no
  /// receiver runs.
  final String? receiver;

  /// The time since the last replayed commit, or null before the first.
  final double? replayDelaySeconds;

  /// The WAL that the standby received and did not apply yet, in bytes.
  final int? unappliedBytes;

  Map<String, Object?> toJson() => {
    'role': inRecovery ? 'mirror' : 'main',
    'inRecovery': inRecovery,
    'receiver': receiver,
    'replayDelaySeconds': replayDelaySeconds,
    'unappliedBytes': unappliedBytes,
  };
}

/// Reads the [MirrorState] of the database.
typedef ReadMirrorState = Future<MirrorState> Function();

/// Whether [method] and [path] ask for the mirror status (GH86-AC2).
bool isMirrorStatusPath(String method, String path) =>
    method == 'GET' && path == '/mirror/status';

/// The answer to every request but the status while the database is a
/// standby (GH86-AC1).
const mirrorRefusal = {
  'mirror': true,
  'message':
      'This Atode server is a mirror. It takes no requests until it is '
      'promoted.',
};

/// The seconds in the `Retry-After` header of [mirrorRefusal].
const mirrorRetryAfterSeconds = 30;

/// The API port of a mirror before its database is promoted (GH86-AC1,
/// GH86-AC3). It answers [mirrorRefusal] with 503 to every request but the
/// status, reads the state every [interval], and closes the port when the
/// database leaves recovery. Then [promoted] completes, and the server
/// starts as a main server on the same port.
final class MirrorGate {
  MirrorGate._(this._server, this._read, this._interval);

  /// Opens the gate on [port] when the database is a standby. A database
  /// that is not in recovery opens no gate, and [promoted] completes at
  /// once (GH86-AC4). A database that does not answer counts as a
  /// standby, so the server never starts on a database that it cannot see.
  static Future<MirrorGate> start({
    required ReadMirrorState read,
    required int port,
    Object? address,
    Duration interval = const Duration(seconds: 5),
    void Function(String line)? log,
  }) async {
    final first = await _tryRead(read);
    if (first != null && !first.inRecovery) {
      return MirrorGate._(null, read, interval).._done.complete();
    }
    final server = await HttpServer.bind(
      address ?? InternetAddress.anyIPv4,
      port,
    );
    log?.call(
      'Mirror mode: the database is a standby. Port ${server.port} '
      'answers 503 until it is promoted.',
    );
    final gate = MirrorGate._(server, read, interval)
      .._last = first
      .._log = log;
    server.listen(gate._answer);
    gate._schedule();
    return gate;
  }

  final HttpServer? _server;
  final ReadMirrorState _read;
  final Duration _interval;
  final _done = Completer<void>();
  MirrorState? _last;
  Timer? _timer;
  void Function(String line)? _log;

  /// The port of the gate, or null when no gate opened.
  int? get port => _server?.port;

  /// Completes when the database leaves recovery and the port is closed.
  Future<void> get promoted => _done.future;

  /// Closes the gate without a promotion, for tests and shutdown.
  Future<void> close() async {
    _timer?.cancel();
    await _server?.close(force: true);
  }

  void _schedule() {
    _timer = Timer(_interval, () async {
      final state = await _tryRead(_read);
      _last = state;
      if (state != null && !state.inRecovery) {
        await _server?.close(force: true);
        _log?.call('Mirror mode: the database was promoted. Starting.');
        if (!_done.isCompleted) _done.complete();
        return;
      }
      if (!_done.isCompleted) _schedule();
    });
  }

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    await request.drain<void>();
    response.headers.contentType = ContentType.json;
    response.headers.set('cache-control', 'no-store');
    if (isMirrorStatusPath(request.method, request.uri.path)) {
      final state = _last;
      if (state == null) {
        response.statusCode = HttpStatus.serviceUnavailable;
        response.write(
          jsonEncode({
            'role': 'mirror',
            'error': 'The database does not answer.',
          }),
        );
      } else {
        response.write(jsonEncode(state.toJson()));
      }
    } else {
      response.statusCode = HttpStatus.serviceUnavailable;
      response.headers.set('retry-after', '$mirrorRetryAfterSeconds');
      response.write(jsonEncode(mirrorRefusal));
    }
    await response.close();
  }

  static Future<MirrorState?> _tryRead(ReadMirrorState read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }
}
