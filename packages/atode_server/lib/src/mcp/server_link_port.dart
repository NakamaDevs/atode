import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_mcp/atode_mcp.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

import '../links/link_quota.dart';
import '../links/postgres_link_store.dart';

/// The links of one account in the database, for the tools of the remote
/// MCP endpoint (GH51-AC20).
///
/// The port has no local copy and no queue: each call reads or writes the
/// database. A ref is the first 8 characters of the SHA-256 of the
/// normalized URL, as in the `atode` command.
final class ServerLinkPort implements LinkPort {
  ServerLinkPort(
    this._pod, {
    required this.accountId,
    required this.clientId,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Serverpod _pod;

  /// Whose links the tools read and write.
  final UuidValue accountId;

  /// The client row of the MCP session, which a saved link names.
  final UuidValue clientId;

  final DateTime Function() _clock;

  static String _digest(Link link) =>
      sha256.convert(utf8.encode(link.normalizedUrl)).toString();

  Future<T> _run<T>(Future<T> Function(PostgresLinkStore store) body) async {
    final session = await _pod.createSession(enableLogging: false);
    try {
      return await body(
        PostgresLinkStore(
          session,
          accountId: accountId,
          clientId: clientId,
          maxLinks: LinkQuota.current.maxLinks,
        ),
      );
    } finally {
      await session.close();
    }
  }

  @override
  Future<void> ready() async {}

  @override
  String refOf(Link link) => _digest(link).substring(0, 8);

  @override
  Future<void> refresh() async {}

  @override
  Future<String?> syncAfterWrite() async => null;

  @override
  Future<PortSaved> save(String url, {String title = ''}) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException('The URL is not an http or https URL.');
    }
    final link = Link.capture(
      url: url,
      title: title,
      savedAt: _clock().toUtc(),
      source: LinkSource.manual,
    );
    try {
      final result = await _run((store) => store.save(link));
      return (link: result.link, created: result.created);
    } on LinkQuotaExceededException catch (refusal) {
      LinkQuota.current.refused(
        refusal,
        account: accountId,
        client: clientId,
        method: 'mcp.save_link',
      );
      // The text goes to the MCP client as it is.
      throw PortNotReadyException(
        'The account has ${refusal.liveLinks} links, and its limit is '
        '${refusal.limit}. Delete links in Atode, then try again.',
      );
    }
  }

  @override
  Future<List<Link>> search(
    String query, {
    required int limit,
    required bool includeArchived,
  }) async {
    final words = [
      for (final word in query.toLowerCase().split(RegExp(r'\s+')))
        if (word.isNotEmpty) word,
    ];
    if (words.isEmpty) return const [];
    // The store reads the titles in pages and stops at the limit, so a
    // call does not load every link of the account (GH77-AC1).
    return _run(
      (store) =>
          store.search(words, includeArchived: includeArchived, limit: limit),
    );
  }

  @override
  Future<List<Link>> list(LinkFilter filter, {required int limit}) async {
    final (archived, read) = switch (filter) {
      LinkFilter.saved => (false, null),
      LinkFilter.unread => (false, false),
      LinkFilter.read => (false, true),
      LinkFilter.archived => (true, null),
    };
    return _run(
      (store) => store.listWhere(archived: archived, read: read, limit: limit),
    );
  }

  @override
  Future<Link> find(String refOrUrl) => _run((store) => _find(store, refOrUrl));

  Future<Link> _find(PostgresLinkStore store, String refOrUrl) async {
    final query = refOrUrl.trim();
    if (query.contains('://')) {
      final String key;
      try {
        key = normalizeUrl(query);
      } on FormatException {
        throw const PortNoSuchLinkException();
      }
      return await store.find(key) ?? (throw const PortNoSuchLinkException());
    }
    final prefix = query.toLowerCase();
    if (!RegExp(r'^[0-9a-f]{4,64}$').hasMatch(prefix)) {
      throw const PortNoSuchLinkException();
    }
    final matches = await store.findByDigestPrefix(prefix);
    if (matches.isEmpty) throw const PortNoSuchLinkException();
    if (matches.length > 1) throw PortLinkNotUniqueException(matches);
    return matches.single;
  }

  @override
  Future<Link> setState(String refOrUrl, LinkChange change) =>
      _run((store) async {
        final found = await _find(store, refOrUrl);
        final now = _clock().toUtc();
        // A change time is never before the save time of its link.
        final at = now.isBefore(found.savedAt) ? found.savedAt : now;
        final changed = switch (change) {
          LinkChange.read => found.isRead ? found : found.markRead(at),
          LinkChange.unread => found.isRead ? found.markUnread() : found,
          LinkChange.archived => found.isArchived ? found : found.archive(at),
        };
        if (identical(changed, found)) return found;
        // The merge of M11: only the field that changed gets a new clock,
        // so a change of another client to another field stays.
        final merged = await store.mergeAll([
          LinkState(
            link: changed,
            readChangedAt: changed.readAt == found.readAt ? found.savedAt : at,
            archivedChangedAt: changed.archivedAt == found.archivedAt
                ? found.savedAt
                : at,
            tagsChangedAt: found.savedAt,
            favoriteChangedAt: found.savedAt,
          ),
        ]);
        return merged.single.link;
      });
}
