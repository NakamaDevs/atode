import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'device_auth.dart';

/// The client side of the browser hand-off (GH-53): the person signs in
/// on the server's page, and the client gets a one-time code that it
/// trades for a device session. The client never sees a passkey, a
/// password, or a pasted token.
///
/// The flow is the OAuth 2.0 authorization code flow with PKCE (RFC 7636,
/// RFC 8252).

/// The `client_id` values that the server knows.
abstract final class HandoffClients {
  static const chromeExtension = 'atode-chrome-extension';
  static const cli = 'atode-cli';
  static const alfred = 'atode-alfred';
  static const desktop = 'atode-desktop';
  static const mcpLocal = 'atode-mcp-local';
}

/// Why a hand-off gave no device session.
enum HandoffFailure {
  /// The person selected Deny, or is not invited (`access_denied`).
  denied,

  /// The answer does not belong to this request, or the server refused
  /// the request or the code.
  failed,

  /// The server did not answer.
  network,
}

/// A hand-off did not finish. It never holds a code, a verifier, or a
/// token.
final class HandoffException implements Exception {
  const HandoffException(this.failure);

  final HandoffFailure failure;

  /// The text for the person (GH53-AC31).
  String get message => switch (failure) {
    HandoffFailure.denied => 'Not invited, or the sign-in was denied.',
    HandoffFailure.failed => 'Sign-in failed.',
    HandoffFailure.network => 'Sign-in failed: could not reach the server.',
  };

  @override
  String toString() => 'HandoffException(${failure.name})';
}

/// What the token route gives for a good code.
final class HandoffResult {
  const HandoffResult({required this.credential, required this.accountName});

  /// The pair of the new device session. Never print it.
  final DeviceCredential credential;

  /// The name of the account, for "Signed in as".
  final String accountName;
}

/// Sends [form] as `application/x-www-form-urlencoded` to [url], and
/// returns the status and the body text.
typedef PostForm = Future<({int status, String body})> Function(
  Uri url,
  Map<String, String> form,
);

String _randomText(Random random) => base64Url
    .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
    .replaceAll('=', '');

/// One hand-off of one client: the URL to open, and the check of what
/// comes back.
final class HandoffRequest {
  HandoffRequest._({
    required this.serverUrl,
    required this.clientId,
    required this.redirectUri,
    required this.state,
    required this.verifier,
    required this.authorizeUrl,
  });

  /// Makes a request with a new `state` and a new PKCE verifier.
  ///
  /// [serverUrl] is the server URL with a trailing slash. [label] is the
  /// name of this device in the device list, and [installationId] makes
  /// a second sign-in of this installation reuse its entry (GH53-AC27).
  factory HandoffRequest.create({
    required String serverUrl,
    required String clientId,
    required String redirectUri,
    required String label,
    String? installationId,
    Random? random,
  }) {
    final source = random ?? Random.secure();
    final state = _randomText(source);
    final verifier = _randomText(source);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    return HandoffRequest._(
      serverUrl: serverUrl,
      clientId: clientId,
      redirectUri: redirectUri,
      state: state,
      verifier: verifier,
      authorizeUrl: Uri.parse(serverUrl)
          .resolve('oauth/authorize')
          .replace(
            queryParameters: {
              'response_type': 'code',
              'client_id': clientId,
              'redirect_uri': redirectUri,
              'state': state,
              'code_challenge': challenge,
              'code_challenge_method': 'S256',
              'label': label,
              'installation_id': ?installationId,
            },
          ),
    );
  }

  /// Reads what [toJson] wrote, or returns null for anything else.
  static HandoffRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final values = [
      for (final key in const [
        'serverUrl',
        'clientId',
        'redirectUri',
        'state',
        'verifier',
        'authorizeUrl',
      ])
        json[key],
    ];
    if (values.any((value) => value is! String || value.isEmpty)) return null;
    final url = Uri.tryParse(values[5]! as String);
    if (url == null) return null;
    return HandoffRequest._(
      serverUrl: values[0]! as String,
      clientId: values[1]! as String,
      redirectUri: values[2]! as String,
      state: values[3]! as String,
      verifier: values[4]! as String,
      authorizeUrl: url,
    );
  }

  /// The request for a store that lasts only as long as the sign-in, such
  /// as `chrome.storage.session`. It holds the verifier: never log it.
  Map<String, Object?> toJson() => {
    'serverUrl': serverUrl,
    'clientId': clientId,
    'redirectUri': redirectUri,
    'state': state,
    'verifier': verifier,
    'authorizeUrl': '$authorizeUrl',
  };

  final String serverUrl;
  final String clientId;
  final String redirectUri;

  /// Ties the answer to this request. Never print it.
  final String state;

  /// The PKCE secret of this request. Never print it.
  final String verifier;

  /// The page to open in the browser.
  final Uri authorizeUrl;

  /// The issuer that the answer must name (RFC 9207): the origin of the
  /// server.
  String get issuer => Uri.parse(serverUrl).origin;

  /// Reads the redirect that the browser came back with, and returns the
  /// one-time code.
  ///
  /// Throws [HandoffException] for another redirect address, a wrong
  /// `state`, a wrong `iss`, an `error`, or no code. The state check is
  /// first: an answer that is not for this request says nothing true.
  String readRedirect(Uri returned) {
    final expected = Uri.parse(redirectUri);
    final Map<String, String> query;
    try {
      query = returned.queryParameters;
    } on Object {
      // A query that is not valid text is not an answer of the server.
      throw const HandoffException(HandoffFailure.failed);
    }
    if (returned.scheme != expected.scheme ||
        returned.host != expected.host ||
        returned.port != expected.port ||
        returned.path != expected.path ||
        !_same(query['state'] ?? '', state) ||
        query['iss'] != issuer) {
      throw const HandoffException(HandoffFailure.failed);
    }
    final error = query['error'];
    if (error != null) {
      throw HandoffException(
        error == 'access_denied'
            ? HandoffFailure.denied
            : HandoffFailure.failed,
      );
    }
    final code = query['code'];
    if (code == null || code.isEmpty) {
      throw const HandoffException(HandoffFailure.failed);
    }
    return code;
  }

  /// Trades [code] for the device session with [post].
  ///
  /// Throws [HandoffException] when the server refuses the code or does
  /// not answer.
  Future<HandoffResult> exchange(
    String code,
    PostForm post, {
    DateTime Function()? clock,
  }) async {
    final ({int status, String body}) answer;
    try {
      answer = await post(Uri.parse(serverUrl).resolve('oauth/token'), {
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': redirectUri,
        'client_id': clientId,
      });
    } on Object {
      throw const HandoffException(HandoffFailure.network);
    }
    if (answer.status != 200) {
      throw HandoffException(
        answer.status >= 500 || answer.status == 0
            ? HandoffFailure.network
            : HandoffFailure.failed,
      );
    }
    final Object? json;
    try {
      json = jsonDecode(answer.body);
    } on FormatException {
      throw const HandoffException(HandoffFailure.failed);
    }
    if (json is! Map) throw const HandoffException(HandoffFailure.failed);
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    final seconds = json['expires_in'];
    final name = json['account_name'];
    if (access is! String ||
        refresh is! String ||
        seconds is! int ||
        json['token_type'] != 'Bearer' ||
        !DeviceCredential(token: refresh).rotates) {
      throw const HandoffException(HandoffFailure.failed);
    }
    return HandoffResult(
      credential: DeviceCredential(
        token: refresh,
        accessToken: access,
        accessUntil: (clock ?? DateTime.now)().toUtc().add(
          Duration(seconds: seconds),
        ),
      ),
      accountName: name is String ? name : '',
    );
  }
}

/// Signs this device out on the server at [serverUrl] (GH53-AC28): the
/// server ends the device of [token] and all its tokens. Returns false
/// when the server did not confirm it. The caller deletes its own copy
/// in both cases.
Future<bool> revokeDevice(String serverUrl, String token, PostForm post) async {
  try {
    final answer = await post(Uri.parse(serverUrl).resolve('oauth/revoke'), {
      'token': token,
    });
    return answer.status == 200;
  } on Object {
    return false;
  }
}

bool _same(String a, String b) {
  var difference = a.length ^ b.length;
  for (var i = 0; i < a.length && i < b.length; i++) {
    difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return difference == 0;
}
