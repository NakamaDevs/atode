/// A stub of the Cloudflare Email Service API for the recovery E2E
/// (GH55-AC21).
///
/// The server under test posts each message here, through
/// `ATODE_EMAIL_API_URL`, which only the test and development run modes
/// accept. The stub keeps the messages, as a test mailbox. It sends
/// nothing.
library;

import 'dart:convert';
import 'dart:io';

/// One message that the server sent.
typedef StubMessage = ({String from, String to, String subject, String text});

final class StubEmail {
  StubEmail._(this._server) {
    _server.listen(_handle);
  }

  static Future<StubEmail> start() async =>
      StubEmail._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;

  static const accountId = '0123456789abcdef0123456789abcdef';
  static const token = 'e2e-stub-email-token';
  static const from = 'recovery@atode.example.test';

  /// Every message, oldest first.
  final messages = <StubMessage>[];

  /// The environment that points the server at this stub.
  Map<String, String> get serverEnvironment => {
    'ATODE_EMAIL_API_URL': 'http://127.0.0.1:${_server.port}/client/v4',
    'ATODE_EMAIL_FROM': from,
    'ATODE_CLOUDFLARE_ACCOUNT_ID': accountId,
    'SERVERPOD_PASSWORD_cloudflareEmailToken': token,
  };

  /// The messages to [address].
  List<StubMessage> to(String address) => [
    for (final message in messages)
      if (message.to == address) message,
  ];

  /// The link in the text of [message] that starts with [prefix].
  static String linkOf(StubMessage message, String prefix) =>
      RegExp('${RegExp.escape(prefix)}\\S+').firstMatch(message.text)![0]!;

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    final body = await utf8.decoder.bind(request).join();
    final good =
        request.method == 'POST' &&
        request.uri.path ==
            '/client/v4/accounts/$accountId/email/sending/send' &&
        request.headers.value(HttpHeaders.authorizationHeader) ==
            'Bearer $token';
    response.headers.contentType = ContentType.json;
    if (!good) {
      response
        ..statusCode = HttpStatus.forbidden
        ..write('{"success":false,"errors":[{"code":10102}],"result":null}');
    } else {
      final json = jsonDecode(body) as Map<String, Object?>;
      final sender = json['from']! as Map<String, Object?>;
      messages.add((
        from: sender['address']! as String,
        to: json['to']! as String,
        subject: json['subject']! as String,
        text: json['text']! as String,
      ));
      response.write('{"success":true,"errors":[],"messages":[],"result":{}}');
    }
    await response.close();
  }
}
