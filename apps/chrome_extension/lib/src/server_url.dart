import 'package:atode_local/atode_local.dart';

const _thisComputer = {'localhost', '127.0.0.1', '::1'};

/// Checks and cleans the server URL of a new sign-in or a new token
/// (GH132-AC2).
///
/// The links and the tokens go to this URL, so it must be `https`. Plain
/// `http` is for a server on this computer only, as in the CLI. A stored
/// sign-in does not come here, so an older `http` server still works
/// (GH132-AC3). Throws [FormatException] for a URL that is not valid.
String parseNewServerUrl(String serverUrl) {
  final text = SyncSettings.parseServerUrl(serverUrl);
  final url = Uri.parse(text);
  if (!url.isScheme('https') && !_thisComputer.contains(url.host)) {
    throw const FormatException(
      'Use https for this server. Plain http is only for a server on this '
      'computer.',
    );
  }
  return text;
}
