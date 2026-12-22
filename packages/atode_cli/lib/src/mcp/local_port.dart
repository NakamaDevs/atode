import 'package:atode_core/atode_core.dart';
import 'package:atode_mcp/atode_mcp.dart';

import '../atode_service.dart';
import '../sync/link_sync.dart';
import '../sync/storage_area.dart';
import '../vault/token_vault.dart';

/// The [LinkPort] of the local MCP server: the local copy of one profile
/// (GH29-AC3 to GH29-AC5, GH29-AC8).
///
/// A write goes to the local copy and its queue, then [syncAfterWrite]
/// sends it with one try. A read uses the local copy; [refresh] first gets
/// the changes of other devices when the last sync is older than
/// [refreshAfter].
final class LocalLinkPort implements LinkPort {
  LocalLinkPort(
    this.service, {
    DateTime Function()? clock,
    this.refreshAfter = const Duration(seconds: 30),
  }) : _clock = clock ?? DateTime.now;

  final AtodeService service;

  /// How old the last sync can be before a read starts a new one.
  final Duration refreshAfter;

  final DateTime Function() _clock;

  /// The time when the last sync of this port ended, and its status.
  DateTime? _lastSync;
  String? _lastStatus;

  /// The sync that runs now, so calls that come together share it.
  Future<String>? _running;

  @override
  Future<void> ready() async {
    final bool signedIn;
    try {
      signedIn = await service.hasCredentials();
    } on VaultException catch (error) {
      throw PortNotReadyException(error.message);
    }
    if (!signedIn) {
      throw PortNotReadyException('Atode is not signed in. $_signInAgain');
    }
  }

  @override
  String refOf(Link link) => linkRef(link);

  String get _signInAgain =>
      'Run "atode login --profile ${service.profile}" in a '
      'terminal, then try again.';

  /// Gets the changes of other devices when the last sync is older than
  /// [refreshAfter]. Calls that come together wait for the same sync. After
  /// a refused token, each call asks the server again.
  ///
  /// Throws [PortNotReadyException] when the server refuses the token: the
  /// person must know that the local copy gets no more changes.
  @override
  Future<void> refresh() async {
    final last = _lastSync;
    final fresh =
        _running == null &&
        last != null &&
        _lastStatus != SyncStatus.refused.name &&
        _clock().difference(last) <= refreshAfter;
    if (fresh) return;
    if (await _sync() == SyncStatus.refused.name) {
      throw PortNotReadyException(
        'The server refused the token of Atode. $_signInAgain',
      );
    }
  }

  @override
  Future<String?> syncAfterWrite() async {
    // A sync that runs now started before this write, so it does not send
    // it. Wait for it, then run a new one.
    for (var running = _running; running != null; running = _running) {
      await running;
    }
    return _sync();
  }

  /// Runs one sync with one try, or joins the one that runs, and returns
  /// the name of its status. It never throws.
  Future<String> _sync() => _running ??= () async {
    var status = SyncStatus.failed.name;
    try {
      final outcome = await service.sync(tries: 1);
      status = (outcome?.status ?? SyncStatus.failed).name;
    } on Object {
      // The change is in the local copy and its queue, so no error of the
      // sync fails the tool.
    } finally {
      _lastSync = _clock();
      _lastStatus = status;
      _running = null;
    }
    return status;
  }();

  @override
  Future<PortSaved> save(String url, {String title = ''}) async {
    // Only the URL check is a FormatException for the tools. A local file
    // that cannot be read also throws one, and that is not a bad URL.
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException('The URL is not an http or https URL.');
    }
    normalizeUrl(url);
    try {
      final result = await service.save(url, title: title);
      return (link: result.link, created: result.created);
    } on FormatException {
      throw StateError('The local copy cannot be read.');
    }
  }

  @override
  Future<List<Link>> search(
    String query, {
    required int limit,
    required bool includeArchived,
  }) => service.search(query, includeArchived: includeArchived, limit: limit);

  @override
  Future<List<Link>> list(LinkFilter filter, {required int limit}) =>
      service.page(switch (filter) {
        LinkFilter.saved => LinkView.live,
        LinkFilter.unread => LinkView.unread,
        LinkFilter.read => LinkView.read,
        LinkFilter.archived => LinkView.archived,
      }, limit);

  @override
  Future<Link> find(String refOrUrl) => _named(() => service.find(refOrUrl));

  @override
  Future<Link> setState(String refOrUrl, LinkChange change) => _named(
    () => switch (change) {
      LinkChange.read => service.markRead(refOrUrl),
      LinkChange.unread => service.markUnread(refOrUrl),
      LinkChange.archived => service.archive(refOrUrl),
    },
  );

  /// Runs [step] and gives its "no link" errors the types of the port.
  Future<Link> _named(Future<Link> Function() step) async {
    try {
      return await step();
    } on NoSuchLinkException {
      throw const PortNoSuchLinkException();
    } on LinkNotUniqueException catch (error) {
      throw PortLinkNotUniqueException(error.matches);
    }
  }
}
