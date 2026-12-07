import 'package:serverpod/serverpod.dart';

/// The public origin of the API server, such as `https://atode-hdd.exe.xyz`.
/// A public port of 0 (tests) means the port the server listens on.
Uri publicOrigin(Serverpod pod) {
  final api = pod.config.apiServer;
  final port = api.publicPort == 0 ? pod.server.port : api.publicPort;
  final standard =
      (api.publicScheme == 'https' && port == 443) ||
      (api.publicScheme == 'http' && port == 80);
  return Uri(
    scheme: api.publicScheme,
    host: api.publicHost,
    port: standard ? null : port,
  );
}
