import 'package:atode_core/atode_core.dart';
import 'package:atode_mcp/atode_mcp.dart';

import '../atode_service.dart';
import '../sync/link_sync.dart';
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

  /// The time of the last sync that this port started.
  DateTime? _lastSync;

  @override
  Future<void> ready() async {
    final bool signedIn;
    try {
      signedIn = await service.hasCredentials();
    } on VaultException catch (error) {
      throw PortNotReadyException(error.message);
    }
    if (!signedIn) {
      throw PortNotReadyException(
        'Atode is not signed in. Run "atode login --token --profile '
        '${service.profile}" in a terminal, then try again.',
      );
    }
  }

  @override
  String refOf(Link link) => linkRef(link);

  @override
  Future<void> refresh() async {
    final last = _lastSync;
    if (last != null && _clock().difference(last) <= refreshAfter) return;
    await syncAfterWrite();
  }

  @override
  Future<String?> syncAfterWrite() async {
    _lastSync = _clock();
    try {
      final outcome = await service.sync(tries: 1);
      return (outcome?.status ?? SyncStatus.failed).name;
    } on Object {
      // The change is in the local copy and its queue, so no error of the
      // sync fails the tool.
      return SyncStatus.failed.name;
    }
  }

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
  Future<List<Link>> list(LinkFilter filter, {required int limit}) async {
    final links = await service.list(
      includeArchived: filter == LinkFilter.archived,
    );
    return links.where(filter.matches).take(limit).toList();
  }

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
