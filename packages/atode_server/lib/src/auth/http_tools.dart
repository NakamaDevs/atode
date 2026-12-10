import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';

import '../guard/guard_middleware.dart';

/// Small tools of the plain HTTP routes: cookies, JSON, forms, and the M9
/// failure limit (GH-53).

/// The most bytes of a request body that these routes read.
const maxBodyBytes = 64 * 1024;

/// 32 random bytes as base64url without padding: 43 characters.
String randomText(Random random) => base64Url
    .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
    .replaceAll('=', '');

/// A `Set-Cookie` value. Every cookie is `HttpOnly` and `Secure`.
String cookieHeader(
  String name,
  String value, {
  required String path,
  required String sameSite,
  required Duration maxAge,
}) =>
    '$name=$value; Path=$path; Max-Age=${maxAge.inSeconds}; HttpOnly; '
    'Secure; SameSite=$sameSite';

/// The value of the cookie [name] of [request], or null.
String? readCookie(Request request, String name) {
  final value = request.headers.cookie?.cookies
      .where((c) => c.name == name)
      .firstOrNull
      ?.value;
  return value == null || value.isEmpty ? null : value;
}

/// The `Origin` header of [request], or null.
String? originOf(Request request) => request.headers['origin']?.firstOrNull;

/// `Cache-Control: no-store`, with [cookies] and [more] headers.
Headers noStore({
  List<String> cookies = const [],
  Map<String, String> more = const {},
}) => Headers.build((headers) {
  headers['cache-control'] = ['no-store'];
  headers['x-content-type-options'] = ['nosniff'];
  headers['referrer-policy'] = ['no-referrer'];
  if (cookies.isNotEmpty) headers['set-cookie'] = cookies;
  for (final entry in more.entries) {
    headers[entry.key] = [entry.value];
  }
});

/// A JSON answer that is never stored.
Response jsonAnswer(
  int status,
  Object body, {
  List<String> cookies = const [],
  Map<String, String> more = const {},
}) => Response(
  status,
  body: Body.fromString(jsonEncode(body), mimeType: MimeType.json),
  headers: noStore(cookies: cookies, more: more),
);

/// A redirect that is never stored.
Response redirectAnswer(
  Uri location, {
  int status = HttpStatus.found,
  List<String> cookies = const [],
}) => Response(
  status,
  headers: noStore(cookies: cookies, more: {'location': location.toString()}),
);

/// The body of [request] as text, or null when it is longer than
/// [maxBodyBytes] or not UTF-8.
Future<String?> readBody(Request request) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in request.body.read()) {
    bytes.add(chunk);
    if (bytes.length > maxBodyBytes) return null;
  }
  try {
    return utf8.decode(bytes.takeBytes());
  } on FormatException {
    return null;
  }
}

/// The body of [request] as a JSON object, or null.
Future<Map<String, Object?>?> readJson(Request request) async {
  final text = await readBody(request);
  if (text == null) return null;
  try {
    final json = jsonDecode(text);
    return json is Map<String, Object?> ? json : null;
  } on FormatException {
    return null;
  }
}

/// The body of [request] as form fields, or null.
Future<Map<String, String>?> readForm(Request request) async {
  final text = await readBody(request);
  if (text == null) return null;
  try {
    return Uri.splitQueryString(text);
  } on Object {
    return null;
  }
}

/// Compares two strings in time that does not depend on where they differ.
bool sameText(String a, String b) {
  final x = utf8.encode(a);
  final y = utf8.encode(b);
  var difference = x.length ^ y.length;
  for (var i = 0; i < y.length; i++) {
    difference |= (i < x.length ? x[i] : 0) ^ y[i];
  }
  return difference == 0;
}

/// The answer for a client IP that is over the M9 failure limit.
Response tooManyFailures() => Response(
  HttpStatus.tooManyRequests,
  body: Body.fromString('Too many requests. Try again later.'),
  headers: noStore(more: {'retry-after': '60'}),
);

/// Thrown by the body of [countedAttempt] for an attempt that failed: a
/// wrong code, a wrong passkey answer, or a wrong verifier.
final class FailedAttempt implements Exception {
  const FailedAttempt(this.answer);

  /// The answer to send.
  final Response answer;
}

/// Runs [attempt] inside the M9 failure limit of the client IP (M9-AC10,
/// GH53-AC29): a guess of a secret that came in the request body.
///
/// [attempt] throws [FailedAttempt] for a wrong secret. That counts as one
/// failure. With too many failures the attempt does not run, and the
/// answer is 429. Outside a guarded request, such as in a unit test, the
/// attempt runs with no count.
Future<Response> countedAttempt(Future<Response> Function() attempt) async {
  final guard = currentGuard();
  final request = currentGuardRequest();
  if (guard == null || request == null) {
    try {
      return await attempt();
    } on FailedAttempt catch (failed) {
      return failed.answer;
    }
  }
  // The key is never a known-good token, so every attempt counts.
  final ticket = guard.beginAuth(request, 'attempt:${request.client.key}');
  if (ticket == null) return tooManyFailures();
  try {
    final answer = await attempt();
    guard.abortAuth(ticket);
    return answer;
  } on FailedAttempt catch (failed) {
    guard.endAuth(ticket, authenticated: false);
    return failed.answer;
  } catch (_) {
    guard.abortAuth(ticket);
    rethrow;
  }
}
