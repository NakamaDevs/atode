/// The password with the Cloudflare API token (GH-55). Its permission is
/// `Email Sending Write`.
const emailTokenPassword = 'cloudflareEmailToken';

const emailFromVariable = 'ATODE_EMAIL_FROM';
const emailAccountVariable = 'ATODE_CLOUDFLARE_ACCOUNT_ID';
const emailApiVariable = 'ATODE_EMAIL_API_URL';
const emailDailyMaxVariable = 'ATODE_EMAIL_DAILY_MAX';

/// The most messages of the server in 24 hours, when the variable is not
/// set (GH55-AC13).
const defaultEmailDailyMax = 200;

final _cloudflareApi = Uri.parse('https://api.cloudflare.com/client/v4');

/// The settings of the email sender (GH-55).
final class EmailConfig {
  const EmailConfig({
    required this.api,
    required this.accountId,
    required this.token,
    required this.from,
  });

  /// The API base, without the `/accounts/...` part.
  final Uri api;
  final String accountId;
  final String token;

  /// The sender address.
  final String from;
}

/// Reads `ATODE_EMAIL_DAILY_MAX`.
///
/// Throws [StateError] for a value that is not a whole number above 0.
int readEmailDailyMax(Map<String, String> environment) {
  final text = environment[emailDailyMaxVariable]?.trim();
  if (text == null || text.isEmpty) return defaultEmailDailyMax;
  final value = int.tryParse(text);
  if (value == null || value < 1) {
    throw StateError('$emailDailyMaxVariable must be a whole number above 0.');
  }
  return value;
}

/// Reads the sender settings, or null when email is off: none of the
/// sender address, the account ID, and the token is set (GH55-AC14).
///
/// Throws [StateError] when only some of the three are set, when one has a
/// bad form, or when `ATODE_EMAIL_API_URL` is set outside the test and
/// development run modes. The error names the setting and no value.
EmailConfig? readEmailConfig(
  String? Function(String name) getPassword,
  Map<String, String> environment, {
  required String runMode,
}) {
  String? clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  final from = clean(environment[emailFromVariable]);
  final accountId = clean(environment[emailAccountVariable]);
  final token = clean(getPassword(emailTokenPassword));
  final apiText = clean(environment[emailApiVariable]);
  var api = _cloudflareApi;
  if (apiText != null) {
    if (runMode != 'test' && runMode != 'development') {
      throw StateError(
        '$emailApiVariable is set. Only the test and development run modes '
        'take it, not $runMode.',
      );
    }
    final parsed = Uri.tryParse(apiText);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      throw StateError('$emailApiVariable must be an http or https URL.');
    }
    api = parsed;
  }
  final missing = [
    if (from == null) emailFromVariable,
    if (accountId == null) emailAccountVariable,
    if (token == null) 'the password $emailTokenPassword',
  ];
  if (missing.length == 3) return null;
  if (missing.isNotEmpty) {
    throw StateError(
      'The email sender needs $emailFromVariable, $emailAccountVariable, '
      'and the password $emailTokenPassword. Not set: ${missing.join(', ')}.',
    );
  }
  if (cleanEmail(from!) == null) {
    throw StateError('$emailFromVariable must be one email address.');
  }
  if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(accountId!)) {
    throw StateError(
      '$emailAccountVariable must be 32 hexadecimal characters.',
    );
  }
  if (token!.runes.any((r) => r <= 0x20 || r >= 0x7f)) {
    throw StateError('The password $emailTokenPassword has a bad character.');
  }
  return EmailConfig(api: api, accountId: accountId, token: token, from: from);
}

/// The longest email address (RFC 5321, section 4.5.3.1.3 gives 256 for a
/// path with its angle brackets).
const maxEmailLength = 254;

/// [typed] as an address in lower case, or null when it is not one address
/// (GH55-AC2). The check is small on purpose: the link in the message is
/// the real check.
String? cleanEmail(String typed) {
  final text = typed.trim().toLowerCase();
  if (text.isEmpty || text.length > maxEmailLength) return null;
  if (text.runes.any((r) => r <= 0x20 || r == 0x7f)) return null;
  final parts = text.split('@');
  if (parts.length != 2) return null;
  final [local, domain] = parts;
  if (local.isEmpty || local.length > 64) return null;
  if (RegExp(r'[<>(),;:\\"\[\]]').hasMatch(text)) return null;
  final labels = domain.split('.');
  if (labels.length < 2 || labels.any((label) => label.isEmpty)) return null;
  return text;
}
