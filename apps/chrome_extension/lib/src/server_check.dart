import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';

import 'link_service.dart';
import 'version.dart';

/// What one check of the Atode server found (M5-AC2).
enum ServerCheck {
  /// `recent` answered with the token.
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

/// Checks the server with one `recent` call of one link.
Future<ServerCheck> checkServerpod(
  SyncSettings settings,
  CredentialStore credentials,
) async {
  final client = openClient(settings, credentials);
  try {
    await client.link.recent(1, build: clientBuild);
    return ServerCheck.connected;
  } on Object catch (error) {
    return classifyServerError(error);
  } finally {
    client.close();
  }
}

/// The link calls of a Serverpod server, with the build of the
/// extension in each read (GH77-AC27).
final class ServerpodRemoteLinks implements RemoteLinks {
  ServerpodRemoteLinks(this.link);

  final EndpointLink link;

  /// Runs [call]. An exception that the server made with a message for
  /// the person comes as [RemoteRefusal].
  static Future<T> _answer<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ClientUpdateRequired catch (error) {
      throw RemoteRefusal(error.message);
    } on LinkQuotaExceeded catch (error) {
      // The account can have room later, so a save waits (GH40-AC19).
      throw RemoteRefusal(error.message, later: true);
    } on InvalidSaveRequest catch (error) {
      throw RemoteRefusal(error.message);
    } on InvalidUpdateRequest catch (error) {
      throw RemoteRefusal(error.message);
    } on InvalidListRequest catch (error) {
      throw RemoteRefusal(error.message);
    }
  }

  static RemotePage _page(LinkStatePage page) => (
    states: [for (final data in page.states) data.toState()],
    cursor: page.cursor,
  );

  @override
  Future<RemotePage> recent({required int limit, String? cursor}) => _answer(
    () async =>
        _page(await link.recent(limit, cursor: cursor, build: clientBuild)),
  );

  @override
  Future<RemotePage> search(
    String query, {
    required int limit,
    String? cursor,
  }) => _answer(
    () async => _page(
      await link.search(query, limit, cursor: cursor, build: clientBuild),
    ),
  );

  @override
  Future<bool> save(Link saved) =>
      _answer(() async => (await link.save([saved.toData()])).single.created);

  @override
  Future<List<SavedLink>> saveAll(List<Link> links) => _answer(
    () async => [
      for (final outcome in await link.save([
        for (final one in links) one.toData(),
      ]))
        (link: outcome.link.toLink(), created: outcome.created),
    ],
  );

  @override
  Future<List<LinkState>> update(List<LinkState> states) => _answer(
    () async => [
      for (final data in await link.update([
        for (final state in states) state.toData(),
      ]))
        data.toState(),
    ],
  );

  @override
  Future<RemotePage> find({
    String? text,
    List<String> tags = const [],
    required int limit,
    String? cursor,
  }) => _answer(
    () async => _page(
      await link.find(
        LinkQuery(text: text, tags: tags.isEmpty ? null : tags),
        limit,
        cursor: cursor,
        build: clientBuild,
      ),
    ),
  );
}

/// Opens the link calls of the server of [settings], for [LinkService].
({RemoteLinks links, void Function() close}) openRemoteLinks(
  SyncSettings settings,
  CredentialStore credentials,
) {
  final client = openClient(settings, credentials);
  return (links: ServerpodRemoteLinks(client.link), close: client.close);
}
