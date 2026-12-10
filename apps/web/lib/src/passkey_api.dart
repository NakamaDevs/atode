import 'package:atode_client/atode_client.dart';

import 'account_api.dart';

/// The person closed the passkey prompt, or the browser stopped it.
class PasskeyCanceled implements Exception {
  const PasskeyCanceled();
}

/// A passkey action failed. [message] is for the person.
class PasskeyFailed implements Exception {
  const PasskeyFailed(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The passkey prompt of the browser (WebAuthn). Each value that is bytes
/// travels as base64url text, as the server sends and reads it.
abstract interface class Authenticator {
  /// False in a browser that has no passkeys.
  bool get supported;

  /// Makes a passkey from the server's [options]. The answer has
  /// `clientDataJSON` and `attestationObject`.
  ///
  /// Throws [PasskeyCanceled] when the person closes the prompt.
  Future<Map<String, Object?>> create(Map<String, Object?> options);

  /// Signs the challenge of the server's [options] with a passkey. The
  /// answer has `id`, `clientDataJSON`, `authenticatorData`, `signature`,
  /// and `userHandle`.
  ///
  /// Throws [PasskeyCanceled] when the person closes the prompt.
  Future<Map<String, Object?>> get(Map<String, Object?> options);
}

/// The answer of one POST: the status and the JSON object, empty when the
/// body is not JSON.
typedef PostAnswer = ({int status, Map<String, Object?> body});

/// Sends [body] as JSON to [path] of the page's own origin, with the
/// session cookie.
typedef PostJson = Future<PostAnswer> Function(
  String path,
  Map<String, Object?> body,
);

/// What the web app does with passkeys (GH-53).
abstract interface class PasskeyApi {
  /// False in a browser that has no passkeys.
  bool get supported;

  /// Signs in with a passkey. After it, the browser has the session
  /// cookie (GH53-AC14).
  Future<void> signIn();

  /// Makes a passkey. With [invite] and [displayName] it makes the
  /// account too. With [recoveryCode] it is a new passkey of the account
  /// of that code. With neither, the session's account gets one more.
  ///
  /// Returns the recovery code that the server shows one time, or null.
  Future<String?> register({
    String? invite,
    String? displayName,
    String? recoveryCode,
  });

  Future<bool> hasGitHub();
  Future<List<PasskeyInfo>> list();
  Future<void> rename(UuidValue id, String label);
  Future<void> delete(UuidValue id);
  Future<String> newRecoveryCode();
}

/// The two passkey ceremonies: the server's options, the browser's
/// prompt, and the server's check.
class PasskeyFlow {
  PasskeyFlow(this._authenticator, this._post);

  final Authenticator _authenticator;
  final PostJson _post;

  bool get supported => _authenticator.supported;

  Future<void> signIn() async {
    _needPasskeys();
    final options = await _send('/auth/passkey/options', {
      'purpose': 'sign-in',
    }, 'This passkey did not work.');
    final answer = await _authenticator.get(options);
    await _send('/auth/passkey/sign-in', answer, 'This passkey did not work.');
  }

  Future<String?> register({
    String? invite,
    String? displayName,
    String? recoveryCode,
  }) async {
    _needPasskeys();
    const notSaved = 'The passkey was not saved. Try again.';
    final options = await _send('/auth/passkey/options', {
      'purpose': 'register',
      'invite': ?invite,
      'displayName': ?displayName,
      'recoveryCode': ?recoveryCode,
    }, notSaved);
    final made = await _authenticator.create(options);
    final answer = await _send('/auth/passkey/register', made, notSaved);
    final code = answer['recoveryCode'];
    return code is String ? code : null;
  }

  void _needPasskeys() {
    if (!supported) {
      throw const PasskeyFailed(
        'This browser does not have passkeys. Use another browser.',
      );
    }
  }

  Future<Map<String, Object?>> _send(
    String path,
    Map<String, Object?> body,
    String fallback,
  ) async {
    final PostAnswer answer;
    try {
      answer = await _post(path, body);
    } on Exception {
      throw const PasskeyFailed('The server did not answer. Try again.');
    }
    if (answer.status == 200) return answer.body;
    if (answer.status == 401) throw const SessionEnded();
    if (answer.status == 429) {
      throw const PasskeyFailed(
        'Too many tries. Wait a minute, then try again.',
      );
    }
    throw PasskeyFailed(switch (answer.body['error']) {
      'invite_invalid' => 'This invite does not work.',
      'recovery_invalid' => 'This recovery code does not work.',
      'bad_name' => 'Enter a name of 1 to 64 characters.',
      'too_many_passkeys' =>
        'This account has the most passkeys it can have. Delete one first.',
      _ => fallback,
    });
  }
}

/// [PasskeyApi] over [PasskeyFlow] and the generated client.
class ServerPasskeyApi implements PasskeyApi {
  ServerPasskeyApi(this._client, this._flow);

  final Client _client;
  final PasskeyFlow _flow;

  @override
  bool get supported => _flow.supported;

  @override
  Future<void> signIn() => _flow.signIn();

  @override
  Future<String?> register({
    String? invite,
    String? displayName,
    String? recoveryCode,
  }) => _flow.register(
    invite: invite,
    displayName: displayName,
    recoveryCode: recoveryCode,
  );

  @override
  Future<bool> hasGitHub() =>
      callServer(() async => (await _client.account.me()).hasGitHub);

  @override
  Future<List<PasskeyInfo>> list() =>
      callServer(() => _client.account.listPasskeys());

  @override
  Future<void> rename(UuidValue id, String label) =>
      callServer(() => _client.account.renamePasskey(id, label));

  @override
  Future<void> delete(UuidValue id) =>
      callServer(() => _client.account.deletePasskey(id));

  @override
  Future<String> newRecoveryCode() =>
      callServer(() => _client.account.newRecoveryCode());
}
