import 'dart:convert';

import 'package:atode_client/atode_client.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'app_client.dart';
import 'pigeon/share_api.g.dart';
import 'transport.dart';

/// Posts [body] as JSON to [url] and returns the status and the body.
typedef PostJson = Future<({int status, String body})> Function(
  Uri url,
  Map<String, Object?> body,
);

/// The passkey sheet of the system.
abstract interface class PasskeyPlatform {
  /// Shows the sheet for [rpId] with [challenge]. Throws a
  /// [PlatformException] with the code `canceled`, `unsupported`, or
  /// `failed`, and on Android also `noPasskey` or `unverified`.
  Future<PasskeyAssertion> signIn(String rpId, String challenge);
}

/// The sheet through Pigeon to `ASAuthorizationController` on iOS, and
/// Credential Manager on Android.
final class PigeonPasskeys implements PasskeyPlatform {
  PigeonPasskeys([PasskeyHost? host]) : _host = host ?? PasskeyHost();

  final PasskeyHost _host;

  @override
  Future<PasskeyAssertion> signIn(String rpId, String challenge) =>
      _host.signIn(rpId, challenge);
}

/// Why a passkey sign-in did not end with a session.
enum PasskeyFailure {
  /// The sheet ended with `canceled`. iOS gives this code also when the
  /// phone has no passkey for the host (GH22-AC20).
  canceled,

  /// The phone has no passkey for the host. On iOS also a failed sheet.
  noPasskey,

  /// The sheet failed for another reason (Android only).
  failed,

  /// Android does not accept this app for the host (GH22-AC21).
  unverified,

  /// The phone cannot show the sheet.
  unsupported,

  /// The server refused the passkey.
  refused,

  /// No answer from the server.
  network;

  /// The message of the sync screen for the relying party [rpId]. It
  /// never holds server text.
  String message(String rpId, AppClient client) => switch (this) {
    // Android can also answer only "canceled" when it has no passkey.
    canceled =>
      'The sign-in stopped. If ${client.system} showed no passkey, this ${client.device} has none '
          'for $rpId. Make one in the Atode web app, or use a token.',
    noPasskey =>
      'No passkey for $rpId on this ${client.device}. Make one in the Atode web app, '
          'or use a token.',
    failed => 'The passkey sign-in did not work. Try again, or use a token.',
    unverified => AppClient.unverified(rpId),
    unsupported =>
      'This ${client.device} cannot use passkeys here. Use a token.',
    refused => 'The server refused the passkey.',
    network => 'Could not reach the server.',
  };
}

/// A passkey sign-in that did not give a session.
final class PasskeyException implements Exception {
  const PasskeyException(this.failure, {this.rpId = ''});

  final PasskeyFailure failure;

  /// The relying party ID that the server sent, or empty before it.
  final String rpId;

  /// The message of the sync screen.
  String message(AppClient client) => failure.message(rpId, client);

  @override
  String toString() => 'PasskeyException(${failure.name})';
}

/// Signs in to the server at [serverUrl] with a passkey of this phone
/// (GH22-AC12): the options of an app-bound challenge, the sheet, and the
/// sign-in that answers a device session in the body.
///
/// Throws [PasskeyException]. Nothing in it holds a token or server text.
Future<HandoffResult> passkeySignIn({
  required String serverUrl,
  required PasskeyPlatform platform,
  required PostJson post,
  required String installationId,
  required AppClient client,
  DateTime Function()? clock,
}) async {
  final base = Uri.parse(serverUrl);
  final options = await _post(post, base.resolve('auth/passkey/options'), {
    'purpose': 'sign-in',
    'client_id': client.id,
  });
  final challenge = options['challenge'];
  final rpId = options['rpId'];
  if (challenge is! String || rpId is! String) {
    throw const PasskeyException(PasskeyFailure.refused);
  }
  final PasskeyAssertion assertion;
  try {
    assertion = await platform.signIn(rpId, challenge);
  } on PlatformException catch (error) {
    throw PasskeyException(switch (error.code) {
      'canceled' => PasskeyFailure.canceled,
      'unsupported' => PasskeyFailure.unsupported,
      'unverified' => PasskeyFailure.unverified,
      'failed' when client == AppClient.android => PasskeyFailure.failed,
      _ => PasskeyFailure.noPasskey,
    }, rpId: rpId);
  }
  final json = await _post(post, base.resolve('auth/passkey/sign-in'), {
    'id': assertion.credentialId,
    'clientDataJSON': assertion.clientDataJson,
    'authenticatorData': assertion.authenticatorData,
    'signature': assertion.signature,
    'userHandle': ?assertion.userHandle,
    'client_id': client.id,
    'label': client.label,
    'installation_id': installationId,
  });
  final access = json['access_token'];
  final refresh = json['refresh_token'];
  final seconds = json['expires_in'];
  final name = json['account_name'];
  if (access is! String ||
      refresh is! String ||
      seconds is! int ||
      json['token_type'] != 'Bearer' ||
      !DeviceCredential(token: refresh).rotates) {
    throw const PasskeyException(PasskeyFailure.refused);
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

Future<Map<String, Object?>> _post(
  PostJson post,
  Uri url,
  Map<String, Object?> body,
) async {
  final ({int status, String body}) answer;
  try {
    answer = await post(url, body);
  } on Object {
    throw const PasskeyException(PasskeyFailure.network);
  }
  if (answer.status >= 500 || answer.status == 0) {
    throw const PasskeyException(PasskeyFailure.network);
  }
  if (answer.status != 200) {
    throw const PasskeyException(PasskeyFailure.refused);
  }
  try {
    final json = jsonDecode(answer.body);
    if (json is Map<String, Object?>) return json;
  } on FormatException {
    // Falls through.
  }
  throw const PasskeyException(PasskeyFailure.refused);
}

/// Posts JSON with the HTTP client of [openTransport]: `URLSession` on
/// iOS, which keeps no response and no cookie on the disk.
Future<({int status, String body})> transportPostJson(
  Uri url,
  Map<String, Object?> body,
) => _send(
  (client) => client.post(
    url,
    headers: const {'content-type': 'application/json'},
    body: jsonEncode(body),
  ),
);

/// Posts a form, as `/oauth/revoke` reads it, with the same client.
Future<({int status, String body})> transportPostForm(
  Uri url,
  Map<String, String> body,
) => _send((client) => client.post(url, body: body));

Future<({int status, String body})> _send(
  Future<http.Response> Function(http.Client client) call,
) async {
  final client = openTransport();
  try {
    final response = await call(client);
    return (status: response.statusCode, body: response.body);
  } finally {
    client.close();
  }
}
