import 'package:serverpod/serverpod.dart' show Serverpod;

/// The address of the test server [pod], with [path] (#45).
///
/// Serverpod 3.4.13 binds `[::]` with port 0, dual-stack. On macOS another
/// process can still bind `127.0.0.1` on the same port, for example a stub
/// or the E2E of another run, and an IPv4 call then reaches that process
/// and gets its 404. `localhost` can resolve to `127.0.0.1`, so the tests
/// call `[::1]`, which only the dual-stack test server holds.
Uri serverUri(Serverpod pod, [String path = '/']) =>
    Uri.parse('http://[::1]:${pod.server.port}$path');
