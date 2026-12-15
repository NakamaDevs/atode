import 'package:atode_client/atode_client.dart';
import 'package:atode_local/atode_local.dart';

import 'version.dart';

/// What one check of the Atode server found (M5-AC2).
enum ServerCheck {
  /// `list` answered with the token.
  connected,

  /// The server refused the token.
  unauthenticated,

  /// No answer, or any other error.
  unreachable,
}

/// Checks the server that [settings] name.
typedef CheckServer = Future<ServerCheck> Function(SyncSettings settings);

/// Maps an error from a server call to a [ServerCheck].
ServerCheck classifyServerError(Object error) =>
    error is ServerpodClientHttpException && error.statusCode == 401
    ? ServerCheck.unauthenticated
    : ServerCheck.unreachable;

/// Opens a client for [settings]. Close it after use.
///
/// [DeviceAuth] sends the access token of the device session. It trades a
/// pasted token, and refreshes the pair, with [credentials] (GH54-AC38).
Client openClient(SyncSettings settings, CredentialStore credentials) =>
    Client(settings.serverUrl)
      ..authKeyProvider = DeviceAuth(
        store: credentials,
        open: () => openDeviceCalls(settings.serverUrl),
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
    return classifyServerError(error);
  } finally {
    client.close();
  }
}

/// Opens a [ServerpodSyncBackend] for [settings], for [LinkSyncer]. Each
/// run opens one, so each run gets its own [CallPacer] (GH38-AC9).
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
    ),
    close: client.close,
  );
}
