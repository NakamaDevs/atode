import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'link_mapping.dart';
import 'protocol/protocol.dart';

/// Spaces the calls of one sync, so a long sync stays under the exe.dev
/// proxy limit of about 1 POST each second after a first burst (GH38-AC9).
///
/// The first [burst] calls go at once. Each later call first waits [gap].
/// Use one pacer for each sync run.
final class CallPacer {
  CallPacer({
    this.burst = 10,
    this.gap = const Duration(seconds: 1),
    Future<void> Function(Duration wait)? delay,
  }) : _delay = delay ?? Future<void>.delayed;

  /// How many calls go before the first wait.
  final int burst;

  /// The wait before each call after [burst].
  final Duration gap;

  final Future<void> Function(Duration wait) _delay;

  /// How many calls this pacer has let through.
  int get calls => _calls;
  var _calls = 0;

  /// Waits, when it must, before one call.
  Future<void> beforeCall() async {
    if (_calls++ >= burst) await _delay(gap);
  }
}

/// A [SyncBackend] on the Atode server's `link` endpoint.
final class ServerpodSyncBackend implements SyncBackend {
  /// Uses [link], usually `client.link`, and pulls [pageSize] links a page.
  ///
  /// With [pacer], each call to the server first passes it (GH38-AC9).
  ///
  /// With [build], each pull tells the server the client build, such as
  /// `mobile/0.7.0` (GH77-AC14). A server with a minimum client version
  /// refuses a pull with no build.
  ///
  /// With [omitNamespaces], the client keeps no data of those
  /// `customAttributes` namespaces (GH77-AC61). The backend asks the
  /// server to leave them out of each `changes` page, and it removes them
  /// from each link and state that the server sends. The server keeps
  /// them: a state with a smaller map and the same clock removes nothing.
  ///
  /// Throws [ArgumentError] when [pageSize] is not from 1 to [maxPageSize].
  ServerpodSyncBackend(
    this._link, {
    this.pageSize = maxPageSize,
    this.pacer,
    this.build,
    this.omitNamespaces = const {},
  }) {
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

  /// Spaces the calls, or null to send them at once.
  final CallPacer? pacer;

  /// The `customAttributes` namespaces that this client does not keep.
  final Set<String> omitNamespaces;

  Link _without(Link link) =>
      omitNamespaces.isEmpty ||
          !link.customAttributes.keys.any(omitNamespaces.contains)
      ? link
      : link.copyWith(
          customAttributes: {
            for (final entry in link.customAttributes.entries)
              if (!omitNamespaces.contains(entry.key)) entry.key: entry.value,
          },
        );

  LinkState _stateWithout(LinkState state) {
    final link = _without(state.link);
    return identical(link, state.link) ? state : state.copyWith(link: link);
  }

  /// The client build that each pull sends, as `<name>/<version>`.
  final String? build;

  Future<T> _call<T>(Future<T> Function() call) async {
    await pacer?.beforeCall();
    return call();
  }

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
        await _call(() => _link.save(batch));
        batch = <LinkData>[];
        bytes = 0;
      }
      batch.add(data);
      bytes += size;
    }
    if (batch.isNotEmpty) await _call(() => _link.save(batch));
  }

  /// Throws [FormatException] when the server sends a link that atode_core
  /// rejects.
  @override
  Future<SyncPage> pull(String? cursor) async {
    final page = await _call(() => _link.list(cursor, pageSize, build: build));
    return SyncPage(
      links: [for (final data in page.links) _without(data.toLink())],
      cursor: page.cursor,
      hasMore: page.hasMore,
    );
  }

  /// Sends [states] in `update` calls of at most [maxSaveBatch] states and
  /// at most [maxSaveBytes] of encoded states, and returns the merged state
  /// of each, in order (M11-AC14). A single state over [maxSaveBytes] goes
  /// alone in its call.
  ///
  /// Throws [FormatException] when the server sends a state that
  /// atode_sync rejects.
  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) async {
    final merged = <LinkState>[];
    var batch = <LinkStateData>[];
    var bytes = 0;
    Future<void> send() async {
      final sent = batch;
      for (final data in await _call(() => _link.update(sent))) {
        merged.add(_stateWithout(data.toState()));
      }
      batch = <LinkStateData>[];
      bytes = 0;
    }

    for (final state in states) {
      final data = state.toData();
      final size = utf8.encode(jsonEncode(data)).length + 1;
      if (batch.isNotEmpty &&
          (batch.length == maxSaveBatch || bytes + size > maxSaveBytes)) {
        await send();
      }
      batch.add(data);
      bytes += size;
    }
    if (batch.isNotEmpty) await send();
    return merged;
  }

  /// Throws [FormatException] when the server sends a state that
  /// atode_sync rejects.
  @override
  Future<StatePage> pullChanges(String? cursor) async {
    final page = await _call(
      () => _link.changes(
        cursor,
        pageSize,
        build: build,
        omit: omitNamespaces.isEmpty ? null : omitNamespaces.toList(),
      ),
    );
    return StatePage(
      states: [for (final data in page.states) _stateWithout(data.toState())],
      cursor: page.cursor,
      hasMore: page.hasMore,
    );
  }
}
