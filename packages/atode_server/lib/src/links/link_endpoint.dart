import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import 'link_mapping.dart';
import 'postgres_link_store.dart';

/// Saves links and reads the list feed of the token's account. Every call
/// needs an API token (M8).
class LinkEndpoint extends Endpoint {
  @override
  bool get requireLogin => true;

  /// The most links one [save] call takes.
  static const maxSaveBatch = 100;

  /// The highest `limit` that [list] takes.
  static const maxListLimit = 500;

  /// Saves [links] and returns one outcome for each, in request order.
  ///
  /// Throws [InvalidSaveRequest], and stores nothing, when there are more
  /// than [maxSaveBatch] links or atode_core rejects one of them.
  Future<List<SaveOutcome>> save(Session session, List<LinkData> links) async {
    if (links.length > maxSaveBatch) {
      throw InvalidSaveRequest(
        message:
            'A save takes at most $maxSaveBatch links, not ${links.length}.',
      );
    }
    final parsed = <Link>[];
    for (final (index, data) in links.indexed) {
      try {
        parsed.add(data.toLink());
      } on FormatException catch (error) {
        throw InvalidSaveRequest(message: 'Link $index: ${error.message}');
      }
    }
    final results = await _store(session).saveAll(parsed);
    return [
      for (final result in results)
        SaveOutcome(link: result.link.toData(), created: result.created),
    ];
  }

  /// Returns the links stored after [cursor], oldest first, at most [limit].
  ///
  /// A null [cursor] starts at the beginning. Throws [InvalidListRequest]
  /// when [limit] is not between 1 and [maxListLimit], or when [cursor] is
  /// not one that [list] returned.
  Future<LinkPage> list(Session session, String? cursor, int limit) async {
    if (limit < 1 || limit > maxListLimit) {
      throw InvalidListRequest(
        message: 'The limit must be between 1 and $maxListLimit, not $limit.',
      );
    }
    final store = _store(session);
    final afterId = cursor == null ? 0 : _decodeCursor(cursor);
    if (afterId > await store.lastIssuedId()) {
      throw InvalidListRequest(message: 'The cursor "$cursor" is not valid.');
    }
    final rows = await store.feed(afterId: afterId, limit: limit + 1);
    final page = rows.take(limit).toList();
    return LinkPage(
      links: [for (final row in page) row.toLink().toData()],
      cursor: _encodeCursor(page.isEmpty ? afterId : page.last.id!),
      hasMore: rows.length > limit,
    );
  }

  /// Merges [states] into the stored links and returns the merged state of
  /// each, in request order (M11).
  Future<List<LinkStateData>> update(
    Session session,
    List<LinkStateData> states,
  ) => throw UnimplementedError();

  /// Returns the states that changed after [cursor], tombstones included,
  /// in change order, at most [limit] (M11).
  Future<ChangePage> changes(Session session, String? cursor, int limit) =>
      throw UnimplementedError();
}

/// The store of the account and client that the authentication handler
/// found for the token.
PostgresLinkStore _store(Session session) {
  final info = session.authenticated!;
  return PostgresLinkStore(
    session,
    accountId: UuidValue.withValidation(info.userIdentifier),
    clientId: UuidValue.withValidation(info.authId),
  );
}

const _cursorPrefix = 'link:';
final _cursorBody = RegExp(r'^(0|[1-9][0-9]{0,17})$');

String _encodeCursor(int id) =>
    base64Url.encode(utf8.encode('$_cursorPrefix$id')).replaceAll('=', '');

int _decodeCursor(String cursor) {
  try {
    final text = utf8.decode(base64Url.decode(base64Url.normalize(cursor)));
    if (text.startsWith(_cursorPrefix)) {
      final body = text.substring(_cursorPrefix.length);
      if (_cursorBody.hasMatch(body)) return int.parse(body);
    }
  } on FormatException {
    // Falls through to the refusal below.
  }
  throw InvalidListRequest(message: 'The cursor "$cursor" is not valid.');
}
