import 'package:postgres/postgres.dart';
import 'package:serverpod/serverpod.dart'
    show DatabaseConfig, Middleware, Method;

import '../auth/http_tools.dart' show jsonAnswer;
import 'mirror_mode.dart';

/// Reads the [MirrorState] of the database of [config] with its own
/// connection, before Serverpod starts (GH-86 decision 4). Each read opens
/// one connection and closes it.
ReadMirrorState postgresMirrorState(DatabaseConfig config) => () async {
  final connection = await Connection.open(
    Endpoint(
      host: config.host,
      port: config.port,
      database: config.name,
      username: config.user,
      password: config.password,
    ),
    settings: ConnectionSettings(
      sslMode: config.requireSsl ? SslMode.require : SslMode.disable,
      connectTimeout: const Duration(seconds: 5),
      queryTimeout: const Duration(seconds: 5),
    ),
  );
  try {
    final rows = await connection.execute(mirrorStateQuery);
    return MirrorState.fromRow(rows.first);
  } finally {
    await connection.close();
  }
};

/// Answers `GET /mirror/status` on a mirror after its takeover
/// (GH86-AC2). Only a server in mirror mode adds it, so a main server
/// answers the path as before.
Middleware mirrorStatus(ReadMirrorState read) =>
    (next) => (request) async {
      final path = request.url.path.startsWith('/')
          ? request.url.path
          : '/${request.url.path}';
      if (request.method != Method.get || !isMirrorStatusPath('GET', path)) {
        return next(request);
      }
      try {
        return jsonAnswer(200, (await read()).toJson());
      } on Object {
        return jsonAnswer(503, {
          'role': 'main',
          'error': 'The database does not answer.',
        });
      }
    };
