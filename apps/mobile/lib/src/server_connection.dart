import 'package:atode_client/atode_client.dart';
import 'package:atode_local/atode_local.dart';

import 'transport.dart';
import 'version.dart';

/// What one check of the Atode server found (M5-AC2, GH20-AC3).
enum ServerCheck {
  /// `list` answered with the token.
  connected,

  /// The server refused the token.
  unauthenticated,

  /// No answer, or any other error.
  unreachable;

  /// The message that the sync screen shows. It never holds server text.
  String get message => switch (this) {
    connected => 'Connected.',
    unauthenticated => 'The server refused the token.',
    unreachable => 'Could not reach the server.',
  };
}

/// Checks the server that the settings name.
typedef CheckServer = Future<ServerCheck> Function(SyncSettings settings);

// The Chrome extension has the same three functions in its
// `server_check.dart`. They stay there, so this issue does not change the
// extension.

/// Opens a client for [settings]. [DeviceAuth] trades the pasted token for
/// a device session and refreshes it, with [credentials] (GH54-AC38).
///
/// Each call goes through the HTTP client of [openTransport]: `URLSession`
/// on iOS (GH21-AC16).
Client openClient(SyncSettings settings, CredentialStore credentials) =>
    openAtodeClient(settings.serverUrl, transport: openTransport)
      ..authKeyProvider = DeviceAuth(
        store: credentials,
        open: () =>
            openDeviceCalls(settings.serverUrl, transport: openTransport),
      );

/// Checks the server with one `list` call of one link.
Future<ServerCheck> checkServerpod(
  SyncSettings settings,
  CredentialStore credentials,
) async {
  final client = openClient(settings, credentials);
  try {
    await client.link.list(null, 1, build: clientBuild);
    return ServerCheck.connected;
  } on Object catch (error) {
    return error is ServerpodClientHttpException && error.statusCode == 401
        ? ServerCheck.unauthenticated
        : ServerCheck.unreachable;
  } finally {
    client.close();
  }
}

/// The `customAttributes` namespaces that the phone does not keep
/// (GH77-AC62). No screen shows the GoodLinks data of a link, and with a
/// large library it is most of the store.
const phoneOmitNamespaces = {'goodlinks'};

/// Opens a backend for one run of [LinkSyncer], with its own [CallPacer].
({ServerpodSyncBackend backend, void Function() close}) openServerpodBackend(
  SyncSettings settings,
  CredentialStore credentials,
) {
  final client = openClient(settings, credentials);
  return (
    backend: ServerpodSyncBackend(
      client.link,
      pacer: CallPacer(),
      build: clientBuild,
      omitNamespaces: phoneOmitNamespaces,
    ),
    close: client.close,
  );
}
