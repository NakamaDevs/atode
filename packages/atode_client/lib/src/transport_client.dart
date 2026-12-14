import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:serverpod_client/serverpod_client.dart';

import 'protocol/client.dart';

/// Makes the HTTP client of one [TransportClient].
typedef OpenTransport = http.Client Function();

/// The generated [Client], with one change: each endpoint call goes
/// through [transport] (GH21-AC13).
///
/// The reason is the TLS library (docs/mobile-export-compliance.md). The
/// Serverpod client makes its calls with `dart:io`, and `dart:io` brings
/// its own TLS. With this class an app selects the HTTP client, for
/// example `URLSession` on iOS.
///
/// `serverpod_client` 3.4.13 has no parameter for an HTTP client, so
/// [callServerEndpoint] does here what the Serverpod client does: the same
/// request, the same errors, and one refresh after a 401. Serverpod 4 has
/// `httpClientOverride` on the generated client. Use it after the upgrade
/// (#63), and remove this class.
///
/// It does not change the streaming calls. Atode has none.
class TransportClient extends Client {
  TransportClient(
    super.host, {
    required this._transport,
    super.connectionTimeout,
  });

  final http.Client _transport;

  @override
  Future<T> callServerEndpoint<T>(
    String endpoint,
    String method,
    Map<String, dynamic> args, {
    bool authenticated = true,
  }) async {
    try {
      return await _call<T>(endpoint, method, args, authenticated);
    } on ServerpodClientUnauthorized {
      // A 401 can mean that the access token ended. Refresh one time.
      final provider = authKeyProvider;
      if (provider is RefresherClientAuthKeyProvider &&
          await provider.refreshAuthKey() == RefreshAuthKeyResult.success) {
        return _call<T>(endpoint, method, args, authenticated);
      }
      rethrow;
    }
  }

  Future<T> _call<T>(
    String endpoint,
    String method,
    Map<String, dynamic> args,
    bool authenticated,
  ) async {
    final context = MethodCallContext(
      endpointName: endpoint,
      methodName: method,
      arguments: args,
    );
    try {
      final key = authenticated ? await authKeyProvider?.authHeaderValue : null;
      final http.Response response;
      try {
        response = await _transport
            .post(
              Uri.parse('$host$endpoint'),
              headers: {
                'content-type': 'application/json; charset=utf-8',
                'authorization': ?key,
              },
              body: utf8.encode(
                SerializationManager.encode({...args, 'method': method}),
              ),
            )
            .timeout(connectionTimeout);
      } on http.ClientException catch (error) {
        throw ServerpodClientException('$error', -1);
      }
      final text = utf8.decode(response.bodyBytes);
      if (response.statusCode != 200) throw _failure(text, response.statusCode);
      final result = T == _typeOf<void>()
          ? null as T
          : serializationManager.decode<T>(text, T);
      onSucceededCall?.call(context);
      return result;
    } catch (error, stack) {
      onFailedCall?.call(context, error, stack);
      rethrow;
    }
  }

  /// The exception for a failed call: the one that the server sent, or one
  /// for the status.
  Exception _failure(String text, int status) {
    if (text.isNotEmpty) {
      try {
        final sent = serializationManager.decodeWithType(text);
        if (sent is SerializableException) return sent;
      } on Object {
        // The body is not an exception of the protocol.
      }
    }
    return switch (status) {
      400 => ServerpodClientBadRequest(text),
      401 => ServerpodClientUnauthorized(),
      403 => ServerpodClientForbidden(),
      404 => ServerpodClientNotFound(),
      500 => ServerpodClientInternalServerError(),
      _ => ServerpodClientException('Unknown error, data: $text', status),
    };
  }

  @override
  void close() {
    _transport.close();
    super.close();
  }
}

Type _typeOf<T>() => T;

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
