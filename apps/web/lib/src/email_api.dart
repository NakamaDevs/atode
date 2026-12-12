import 'account_api.dart';
import 'passkey_api.dart' show PostAnswer, PostJson;

/// The recovery email of the account: if this server sends email, the
/// verified address, and the address that waits for its check.
typedef EmailStatus = ({bool available, String? email, String? pending});

/// What the web app does with the recovery email (GH-55).
abstract interface class EmailApi {
  Future<EmailStatus> status();

  /// Stores [email] as the address that waits. The server sends the check
  /// link to it.
  Future<void> set(String email);

  /// Deletes the address and the address that waits.
  Future<void> remove();

  /// Makes the address of the check link [code] the address of its
  /// account.
  Future<void> verify(String code);

  /// Asks for a recovery link to [email]. The answer does not say if an
  /// account has the address.
  Future<void> recover(String email);
}

/// [EmailApi] over the `/auth/email/` routes of the page's own origin. A
/// 401 becomes [SessionEnded], and each other refusal an [ApiRefused]
/// with a text for the person.
class ServerEmailApi implements EmailApi {
  ServerEmailApi(this._post);

  final PostJson _post;

  @override
  Future<EmailStatus> status() async {
    final body = await _send('status', const {});
    final email = body['email'];
    final pending = body['pending'];
    return (
      available: body['available'] == true,
      email: email is String ? email : null,
      pending: pending is String ? pending : null,
    );
  }

  @override
  Future<void> set(String email) => _send('set', {'email': email});

  @override
  Future<void> remove() => _send('remove', const {});

  @override
  Future<void> verify(String code) => _send('verify', {'code': code});

  @override
  Future<void> recover(String email) => _send('recover', {'email': email});

  Future<Map<String, Object?>> _send(
    String route,
    Map<String, Object?> body,
  ) async {
    final PostAnswer answer;
    try {
      answer = await _post('/auth/email/$route', body);
    } on Exception {
      throw const ApiRefused('The server did not answer. Try again.');
    }
    if (answer.status == 200) return answer.body;
    if (answer.status == 401) throw const SessionEnded();
    if (answer.status == 429) {
      throw const ApiRefused('Too many tries. Wait an hour, then try again.');
    }
    throw ApiRefused(switch (answer.body['error']) {
      'bad_email' => 'Enter one email address.',
      'email_off' => 'This server sends no email.',
      'email_invalid' =>
        'This link does not work. Set the address again on the account '
            'page.',
      _ => 'The server did not answer. Try again.',
    });
  }
}
