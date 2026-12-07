import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'protocol/client.dart';

/// A [SyncBackend] on the Atode server's `link` endpoint.
final class ServerpodSyncBackend implements SyncBackend {
  /// Uses [link], usually `client.link`, and pulls [pageSize] links a page.
  ServerpodSyncBackend(this._link, {this.pageSize = 500});

  // ignore: unused_field
  final EndpointLink _link;

  /// How many links one [pull] asks for, from 1 to 500.
  final int pageSize;

  @override
  Future<void> push(Iterable<Link> links) => throw UnimplementedError('push');

  @override
  Future<SyncPage> pull(String? cursor) => throw UnimplementedError('pull');
}
