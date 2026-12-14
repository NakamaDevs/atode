import 'package:atode_client/atode_client.dart'
    show
        CredentialStore,
        DeviceCredential,
        FixedCredentialStore,
        MemoryCredentialStore,
        ServerpodClientException,
        ServerpodClientHttpException;

import '../atode_api.dart';

/// The result of a sign-in: credentials that the server accepts.
final class SignedIn {
  const SignedIn({required this.serverUrl, required this.credential});

  /// The server URL with a trailing slash.
  final String serverUrl;

  /// The credential for the vault: the pair of the device session after
  /// the trade (GH54-AC32), or the token as it came. Never print it.
  final DeviceCredential credential;
}

/// A sign-in did not give credentials. [message] is for the person, and
/// never holds a token.
final class SignInException implements Exception {
  const SignInException(this.message, {this.network = false});

  final String message;

  /// True when the server did not answer, so the credentials may be good.
  final bool network;

  @override
  String toString() => 'SignInException: $message';
}

/// One way to get credentials for a server.
///
/// [PastedTokenSignIn] takes a token from the web app. `BrowserSignIn`
/// opens the sign-in page of the server with a loopback redirect and PKCE
/// (#53). The vault, the store, and the commands are the same for both.
abstract interface class SignIn {
  /// Gets and checks credentials for [serverUrl].
  ///
  /// Throws [SignInException] when it gets none.
  Future<SignedIn> signIn(String serverUrl);
}

/// Returns [raw] as a server URL with a trailing slash.
///
/// The token goes to this URL, so it must be `https`. Plain `http` is for a
/// server on this computer only (`localhost`, `127.0.0.1`, `[::1]`).
///
/// Throws [FormatException] for any other URL.
String checkServerUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      uri.host.isEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.userInfo.isNotEmpty) {
    throw const FormatException(
      'The server URL must look like https://atode.example/.',
    );
  }
  const local = {'localhost', '127.0.0.1', '::1'};
  if (uri.scheme != 'https' &&
      !(uri.scheme == 'http' && local.contains(uri.host))) {
    throw const FormatException(
      'The server URL must start with https://. Plain http:// is for a '
      'server on this computer only.',
    );
  }
  final text = uri.toString();
  return text.endsWith('/') ? text : '$text/';
}

/// Sign-in with a token that the person made in the web app and pasted
/// (GH34-AC5).
///
/// The check call trades the token for the pair of a device session, so
/// the pasted token works one time (GH54-AC32). With [trade] false, for a
/// token from `ATODE_TOKEN`, the token stays as it is (GH54-AC35).
final class PastedTokenSignIn implements SignIn {
  PastedTokenSignIn({
    required this.readToken,
    this.open = openServerpodApi,
    this.trade = true,
  });

  /// Whether the sign-in trades the token for a device session.
  final bool trade;

  /// Reads the pasted token, or null when there is none. It comes from
  /// standard input, never from a command-line argument.
  final Future<String?> Function() readToken;

  final OpenApi open;

  @override
  Future<SignedIn> signIn(String serverUrl) async {
    final token = (await readToken())?.trim() ?? '';
    if (token.isEmpty) {
      throw const SignInException('No token came on standard input.');
    }
    if (token.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
      throw const SignInException('That is not a token: a token is one word.');
    }
    final CredentialStore store = trade
        ? MemoryCredentialStore(DeviceCredential(token: token))
        : FixedCredentialStore(token);
    final api = open(serverUrl, store);
    try {
      await api.check();
      return SignedIn(serverUrl: serverUrl, credential: (await store.read())!);
    } on ServerpodClientException catch (error) {
      // The trade is done, so the server took the token and the pasted
      // one works no more. Keep the pair, or the person is locked out
      // because a later call failed.
      final traded = await store.read();
      if (trade && traded != null && traded.rotates) {
        return SignedIn(serverUrl: serverUrl, credential: traded);
      }
      // An error with no HTTP answer has no status: the network failed.
      final status = error is ServerpodClientHttpException
          ? error.statusCode
          : -1;
      if (status == 401) {
        throw const SignInException('The server refused the token.');
      }
      throw SignInException(
        status > 0
            ? 'Sign-in failed: the server answered with error '
                  '$status.'
            : 'Sign-in failed: could not reach the server.',
        network: true,
      );
    } on SignInException {
      rethrow;
    } on Object {
      throw const SignInException(
        'Sign-in failed: could not reach the server.',
        network: true,
      );
    } finally {
      api.close();
    }
  }
}
