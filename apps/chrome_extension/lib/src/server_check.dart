import 'package:atode_client/atode_client.dart';

import 'link_syncer.dart';
import 'sync_settings.dart';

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
    error is ServerpodClientException && error.statusCode == 401
    ? ServerCheck.unauthenticated
    : ServerCheck.unreachable;

/// Opens a client for [settings]. Close it after use.
Client openClient(SyncSettings settings) =>
    Client(settings.serverUrl)..authKeyProvider = ApiTokenAuth(settings.token);

/// Checks the server with one `list` call of one link.
Future<ServerCheck> checkServerpod(SyncSettings settings) async {
  final client = openClient(settings);
  try {
    await client.link.list(null, 1);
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
) {
  final client = openClient(settings);
  return (
    backend: ServerpodSyncBackend(client.link, pacer: CallPacer()),
    close: client.close,
  );
}
