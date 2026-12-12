import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'email_config.dart';

/// One message. It has a plain text and an HTML form of the same content.
typedef EmailMessage = ({String to, String subject, String text, String html});

/// The sender did not take a message. It holds the HTTP status and the
/// error codes of the sender, and never a value of the message.
final class EmailNotSent implements Exception {
  const EmailNotSent(this.status, this.codes);

  /// The HTTP status, or 0 when there was no answer.
  final int status;
  final List<int> codes;

  @override
  String toString() =>
      'status $status${codes.isEmpty ? '' : ', codes ${codes.join(' ')}'}';
}

/// Sends the messages of account recovery (GH-55).
abstract interface class EmailSender {
  /// Throws [EmailNotSent] when the sender does not take the message.
  Future<void> send(EmailMessage message);
}

/// How long one call to the sender can take (GH55-AC15).
const emailTimeout = Duration(seconds: 10);

/// Cloudflare Email Service, through its REST API (GH55-AC15).
final class CloudflareEmailSender implements EmailSender {
  CloudflareEmailSender(this._config, {this.timeout = emailTimeout});

  final EmailConfig _config;
  final Duration timeout;

  @override
  Future<void> send(EmailMessage message) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      await _post(http, message).timeout(timeout);
    } on EmailNotSent {
      rethrow;
    } on Object {
      // A timeout, a closed socket, or an answer that is not JSON.
      throw const EmailNotSent(0, []);
    } finally {
      http.close(force: true);
    }
  }

  Future<void> _post(HttpClient http, EmailMessage message) async {
    final base = _config.api;
    final url = base.replace(
      path:
          '${base.path.replaceFirst(RegExp(r'/$'), '')}'
          '/accounts/${_config.accountId}/email/sending/send',
    );
    final request = await http.postUrl(url);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer ${_config.token}')
      ..contentType = ContentType.json;
    request.add(
      utf8.encode(
        jsonEncode({
          'from': {'address': _config.from, 'name': 'Atode'},
          'to': message.to,
          'subject': message.subject,
          'text': message.text,
          'html': message.html,
        }),
      ),
    );
    final response = await request.close();
    final text = await utf8.decoder.bind(response).join();
    Object? body;
    try {
      body = jsonDecode(text);
    } on FormatException {
      body = null;
    }
    final json = body is Map<String, Object?>
        ? body
        : const <String, Object?>{};
    if (response.statusCode == HttpStatus.ok && json['success'] == true) return;
    final errors = json['errors'];
    throw EmailNotSent(response.statusCode, [
      if (errors is List)
        for (final error in errors)
          if (error is Map && error['code'] is int) error['code'] as int,
    ]);
  }
}
