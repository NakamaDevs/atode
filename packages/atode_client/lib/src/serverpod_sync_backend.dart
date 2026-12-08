import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'link_mapping.dart';
import 'protocol/protocol.dart';

/// A [SyncBackend] on the Atode server's `link` endpoint.
final class ServerpodSyncBackend implements SyncBackend {
  /// Uses [link], usually `client.link`, and pulls [pageSize] links a page.
  ///
  /// Throws [ArgumentError] when [pageSize] is not from 1 to [maxPageSize].
  ServerpodSyncBackend(this._link, {this.pageSize = maxPageSize}) {
    RangeError.checkValueInInterval(pageSize, 1, maxPageSize, 'pageSize');
  }

  /// The most links one `save` call takes on the server.
  static const maxSaveBatch = 100;

  /// The most bytes of links one `save` call sends. The server refuses a
  /// request over 512 KiB, and this leaves room for the rest of the request.
  static const maxSaveBytes = 256 * 1024;

  /// The highest `limit` of the server's `list`.
  static const maxPageSize = 500;

  final EndpointLink _link;

  /// How many links one [pull] asks for.
  final int pageSize;

  /// Sends [links] in `save` calls of at most [maxSaveBatch] links and at
  /// most [maxSaveBytes] of encoded links. A single link over
  /// [maxSaveBytes] goes alone in its call.
  @override
  Future<void> push(Iterable<Link> links) async {
    var batch = <LinkData>[];
    var bytes = 0;
    for (final link in links) {
      final data = link.toData();
      final size = utf8.encode(jsonEncode(data)).length + 1;
      if (batch.isNotEmpty &&
          (batch.length == maxSaveBatch || bytes + size > maxSaveBytes)) {
        await _link.save(batch);
        batch = <LinkData>[];
        bytes = 0;
      }
      batch.add(data);
      bytes += size;
    }
    if (batch.isNotEmpty) await _link.save(batch);
  }

  /// Throws [FormatException] when the server sends a link that atode_core
  /// rejects.
  @override
  Future<SyncPage> pull(String? cursor) async {
    final page = await _link.list(cursor, pageSize);
    return SyncPage(
      links: [for (final data in page.links) data.toLink()],
      cursor: page.cursor,
      hasMore: page.hasMore,
    );
  }

  /// Not built yet (M11).
  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) =>
      throw UnimplementedError();

  /// Not built yet (M11).
  @override
  Future<StatePage> pullChanges(String? cursor) => throw UnimplementedError();
}
