/// A server that signs in through a stub GitHub answers only on this
/// computer (GH48-AC14).
///
/// The stub signs in anybody as the account it names, with no page to
/// approve. The development stack and the tests use it. Serverpod 3.4.13
/// binds both servers to every interface (`InternetAddress.anyIPv6` in
/// `server.dart` and `web_server.dart`), so another computer on the network
/// could reach the stub sign-in. This middleware refuses each request whose
/// remote address is not a loopback address, on the API port and on the
/// admin port.
library;

import 'package:serverpod/serverpod.dart';

/// The variables that point the server at a stub GitHub. The server accepts
/// them in the development and test run modes only.
const stubGitHubVariables = ['ATODE_GITHUB_WEB_URL', 'ATODE_GITHUB_API_URL'];

/// True when [environment] points the server at a stub GitHub.
bool usesStubGitHub(Map<String, String> environment) => stubGitHubVariables.any(
  (name) => (environment[name] ?? '').trim().isNotEmpty,
);

/// True for `127.0.0.0/8`, `::1`, and an IPv4-mapped `127.0.0.0/8`.
bool isLoopbackAddress(IPAddress address) {
  final bytes = address.bytes;
  if (bytes.length == 4) return bytes[0] == 127;
  final mapped =
      bytes.take(10).every((byte) => byte == 0) &&
      bytes[10] == 0xff &&
      bytes[11] == 0xff;
  if (mapped) return bytes[12] == 127;
  return bytes.take(15).every((byte) => byte == 0) && bytes[15] == 1;
}

/// Answers 403 to each request from an address that is not a loopback
/// address.
Middleware loopbackOnly() =>
    (next) => (request) {
      if (isLoopbackAddress(request.connectionInfo.remote.address)) {
        return next(request);
      }
      return Response(
        403,
        body: Body.fromString(
          'This development server answers on this computer only.',
        ),
      );
    };
