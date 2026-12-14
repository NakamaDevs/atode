import 'package:http/http.dart' as http;

import 'protocol/client.dart';

/// Makes the HTTP client of one [TransportClient].
typedef OpenTransport = http.Client Function();

/// The generated [Client], with one change: each endpoint call goes
/// through [transport] (GH21-AC13).
///
/// The reason is the TLS library (docs/mobile-export-compliance.md). With
/// no HTTP client of the app, the Serverpod client makes its calls with
/// `dart:io`, and `dart:io` brings its own TLS. With this class an app
/// selects the HTTP client, for example `URLSession` on iOS.
///
/// The class passes [transport] to `httpClientOverride` of the generated
/// client (`serverpod_client` 4). The request, the errors, and the one
/// refresh after a 401 are those of the Serverpod client. [close] closes
/// [transport].
class TransportClient extends Client {
  TransportClient(
    super.host, {
    required http.Client transport,
    super.connectionTimeout,
  }) : super(httpClientOverride: transport);
}

/// Opens a client on the server at [serverUrl]. With [transport], each
/// call goes through the HTTP client that it makes. With no [transport],
/// the client is the generated one.
Client openAtodeClient(
  String serverUrl, {
  OpenTransport? transport,
  Duration? connectionTimeout,
}) => transport == null
    ? Client(serverUrl, connectionTimeout: connectionTimeout)
    : TransportClient(
        serverUrl,
        transport: transport(),
        connectionTimeout: connectionTimeout,
      );
