import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart' show LinkState;
import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import 'link_mapping.dart';
import 'client_versions.dart';
import 'link_quota.dart';
import 'postgres_link_store.dart';

/// Saves, changes, and deletes links, and reads the change feed of the
/// token's account. Every call needs an API token (M8).
class LinkEndpoint extends Endpoint {
  @override
  bool get requireLogin => true;

  /// The most links one [save] call takes.
  static const maxSaveBatch = 100;

  /// The highest `limit` that [list] takes.
  static const maxListLimit = 500;

  /// The most namespace names that [changes] takes in `omit`.
  static const maxOmit = 8;

  /// Saves [links] and returns one outcome for each, in request order.
  ///
  /// Throws [InvalidSaveRequest], and stores nothing, when there are more
  /// than [maxSaveBatch] links or atode_core rejects one of them. Throws
  /// [LinkQuotaExceeded], and stores nothing, when the new links take the
  /// account above its link limit (GH40-AC3).
  Future<List<SaveOutcome>> save(Session session, List<LinkData> links) async {
    if (links.length > maxSaveBatch) {
      throw InvalidSaveRequest(
        message:
            'A save takes at most $maxSaveBatch links, not ${links.length}.',
      );
    }
    final now = DateTime.now().toUtc();
    final parsed = <Link>[];
    for (final (index, data) in links.indexed) {
      final Link link;
      try {
        link = data.toLink();
      } on FormatException catch (error) {
        throw InvalidSaveRequest(message: 'Link $index: ${error.message}');
      }
      // savedAt is a merge clock since M11: a fast clock must not win
      // every later merge (M11-AC8).
      parsed.add(
        link.savedAt.isAfter(now.add(clockSlack))
            ? link.copyWith(savedAt: now)
            : link,
      );
    }
    final results = await _withinQuota(
      session,
      'save',
      (store) => store.saveAll(parsed),
    );
    return [
      for (final result in results)
        SaveOutcome(link: result.link.toData(), created: result.created),
    ];
  }

  /// The most writes one [putAttributes] call takes.
  static const maxAttributesBatch = 100;

  /// Replaces one namespace of the `customAttributes` of each link, and
  /// returns one result for each write, in request order (GH41-AC12).
  ///
  /// The namespace `atode` is not replaced: the server merges the written
  /// value with the stored value by highlight, with `mergeAtodeAttributes`
  /// (GH-83). A write that merges to the stored value is
  /// [AttributesResult.unchanged].
  ///
  /// Only the named namespace changes. The server sets its `source` to the
  /// namespace and its `importedAt` to the server's time. A link that is
  /// missing or deleted gives [AttributesResult.notFound]; the call never
  /// brings back a deleted link and never changes a link's own fields.
  ///
  /// Throws [InvalidAttributesRequest], and changes nothing, when there are
  /// more than [maxAttributesBatch] writes, a namespace name or a value is
  /// not valid, or a result breaks a rule of GH41-AC2 (GH41-AC13).
  Future<List<AttributesResult>> putAttributes(
    Session session,
    List<AttributesUpdate> updates,
  ) async {
    if (updates.length > maxAttributesBatch) {
      throw InvalidAttributesRequest(
        message:
            'A putAttributes call takes at most $maxAttributesBatch writes, '
            'not ${updates.length}.',
      );
    }
    final writes =
        <
          ({String normalizedUrl, String namespace, Map<String, Object?> value})
        >[];
    for (final (index, update) in updates.indexed) {
      // The name first: it has only [a-z0-9_-], so it is safe in JSON text.
      if (!customAttributesNamespace.hasMatch(update.namespace)) {
        throw InvalidAttributesRequest(
          message: 'Write $index: the namespace is not valid.',
        );
      }
      final Map<String, Object?> value;
      try {
        // Checked as the one namespace of a map, by the GH41-AC2 rules.
        final checked = decodeCustomAttributes(
          '{"${update.namespace}":${update.value}}',
        );
        if (checked.length != 1) {
          throw const FormatException('the value is not one JSON object');
        }
        value = checked[update.namespace]! as Map<String, Object?>;
      } on FormatException catch (error) {
        throw InvalidAttributesRequest(
          message: 'Write $index: ${error.message}',
        );
      }
      writes.add((
        normalizedUrl: update.normalizedUrl,
        namespace: update.namespace,
        value: value,
      ));
    }
    try {
      return await _store(session)
          .putAttributes(writes, now: DateTime.now().toUtc());
    } on ArgumentError catch (error) {
      throw InvalidAttributesRequest(message: '${error.message}.');
    }
  }

  /// The most states one [update] call takes.
  static const maxUpdateBatch = 100;

  /// How far after the server's clock a client time may be before the
  /// server sets it to its own clock (M11-AC8).
  static const clockSlack = Duration(minutes: 5);

  /// Returns the live links that changed after [cursor], in change order,
  /// at most [limit]. A link that changed after the cursor comes again
  /// with its new values; tombstones never come (M11-AC12).
  ///
  /// A null [cursor] starts at the beginning. Throws [InvalidListRequest]
  /// when [limit] is not between 1 and [maxListLimit], or when [cursor] is
  /// not one that [list] or [changes] returned. Throws
  /// [ClientUpdateRequired] when the server does not serve [build]
  /// (GH77-AC10).
  Future<LinkPage> list(
    Session session,
    String? cursor,
    int limit, {
    String? build,
  }) async {
    _checkBuild(build);
    final store = _store(session);
    final after = await _checkFeedRequest(store, cursor, limit);
    final rows = await store.feed(after: after, limit: limit + 1);
    final page = rows.take(limit).toList();
    return LinkPage(
      links: [for (final row in page) row.toLink().toData()],
      cursor: _encodeCursor(page.isEmpty ? after : page.last.row.changeSeq),
      hasMore: rows.length > limit,
    );
  }

  /// The most links of one [recent] or [search] page.
  static const maxPageLimit = 100;

  /// The most characters of a [search] query.
  static const maxQueryLength = 200;

  /// Returns one page of the links that are not archived, newest `savedAt`
  /// first, at most [limit], as states with no `customAttributes`
  /// (GH77-AC29, AC30). A null [cursor] starts at the newest link. The
  /// cursor of the answer is null when no link follows.
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [maxPageLimit], or when [cursor] is not one that [recent] or [search]
  /// returned. Throws [ClientUpdateRequired] when the server does not
  /// serve [build] (GH77-AC33).
  Future<LinkStatePage> recent(
    Session session,
    int limit, {
    String? cursor,
    String? build,
  }) async {
    _checkBuild(build);
    final after = _checkPageRequest(cursor, limit);
    return _statePage(
      await _store(session).statePage(limit: limit, after: after),
    );
  }

  /// Returns one page of [recent] with only the links whose title or URL
  /// holds each word of [query], in any letter case (GH77-AC32). A query
  /// with no word gives no link.
  ///
  /// Throws as [recent] does, and [InvalidListRequest] when [query] has
  /// more than [maxQueryLength] characters.
  Future<LinkStatePage> search(
    Session session,
    String query,
    int limit, {
    String? cursor,
    String? build,
  }) async {
    _checkBuild(build);
    final after = _checkPageRequest(cursor, limit);
    if (query.length > maxQueryLength) {
      throw InvalidListRequest(
        message: 'The query must have at most $maxQueryLength characters.',
      );
    }
    final words = [
      for (final word in query.toLowerCase().split(RegExp(r'\s+')))
        if (word.isNotEmpty) word,
    ];
    return _statePage(
      await _store(session).statePage(limit: limit, words: words, after: after),
    );
  }

  /// The most words of a [find] text (GH-97).
  static const maxQueryWords = 16;

  /// The most characters of the [find] attributes JSON (GH-97).
  static const maxAttributesLength = 4096;

  /// Returns one page of the live links that match [query], in the order
  /// of [recent], at most [limit], with their customAttributes (GH-97).
  /// The cursor of the answer is null when no link follows.
  ///
  /// Throws [InvalidListRequest] as [recent] does, and when [query] is not
  /// valid (GH97-AC12). Throws [ClientUpdateRequired] when the server does
  /// not serve [build].
  Future<LinkStatePage> find(
    Session session,
    LinkQuery query,
    int limit, {
    String? cursor,
    String? build,
  }) async {
    _checkBuild(build);
    return findIn(_store(session), query, limit, cursor);
  }

  /// One page of [find] from [store]: the checks, the query, and the
  /// cursor of [find]. The `account.findLinks` call of the web app uses it
  /// too, so both give the same pages and refusals (GH99-AC2, AC3).
  static Future<LinkStatePage> findIn(
    PostgresLinkStore store,
    LinkQuery query,
    int limit,
    String? cursor,
  ) async {
    final after = _checkPageRequest(cursor, limit);
    final filter = _checkQuery(query);
    final page = await store.findPage(
      filter: filter,
      limit: limit,
      after: after,
    );
    return LinkStatePage(
      states: [for (final state in page.states) state.toData()],
      cursor: page.next == null ? null : _encodePlace(page.next!),
    );
  }

  /// [query] as a [FindFilter], after the checks of GH97-AC12.
  static FindFilter _checkQuery(LinkQuery query) {
    Never refuse(String message) => throw InvalidListRequest(message: message);
    final text = query.text ?? '';
    if (text.length > maxQueryLength) {
      refuse('The text must have at most $maxQueryLength characters.');
    }
    final words = searchWords(text);
    if (words.length > maxQueryWords) {
      refuse('The text must have at most $maxQueryWords words.');
    }
    final source = query.source;
    if (source != null && !LinkSource.values.any((s) => s.name == source)) {
      refuse('The source "$source" is not known.');
    }
    String? attributes;
    if (query.attributes case final String json) {
      if (json.length > maxAttributesLength) {
        refuse(
          'The attributes must have at most $maxAttributesLength '
          'characters.',
        );
      }
      Object? value;
      try {
        value = jsonDecode(json);
      } on FormatException {
        refuse('The attributes must be the JSON text of an object.');
      }
      if (value is! Map) {
        refuse('The attributes must be the JSON text of an object.');
      }
      attributes = jsonEncode(value);
    }
    final from = query.savedFrom?.toUtc();
    final before = query.savedBefore?.toUtc();
    if (from != null && before != null && !before.isAfter(from)) {
      refuse('savedBefore must be after savedFrom.');
    }
    return FindFilter(
      words: words,
      archived: query.archived,
      read: query.read,
      tags: [...?query.tags],
      hasHighlights: query.hasHighlights,
      hasArticle: query.hasArticle,
      source: source,
      savedFrom: from,
      savedBefore: before,
      attributes: attributes,
    );
  }

  static LinkStatePage _statePage(
    ({List<LinkState> states, ListPlace? next}) page,
  ) => LinkStatePage(
    states: [
      // The popup needs no customAttributes, and a page stays small.
      for (final state in page.states)
        state.toData()..link.customAttributes = null,
    ],
    cursor: page.next == null ? null : _encodePlace(page.next!),
  );

  /// Returns the place of [cursor] after the checks of GH77-AC31.
  static ListPlace? _checkPageRequest(String? cursor, int limit) {
    if (limit < 1 || limit > maxPageLimit) {
      throw InvalidListRequest(
        message: 'The limit must be between 1 and $maxPageLimit, not $limit.',
      );
    }
    if (cursor == null) return null;
    try {
      final parts = jsonDecode(utf8.decode(base64Url.decode(cursor)));
      if (parts is List &&
          parts.length == 2 &&
          parts[0] is String &&
          parts[1] is String &&
          _placeTime.hasMatch(parts[0] as String)) {
        return (saved: parts[0] as String, key: parts[1] as String);
      }
    } on FormatException {
      // Refused below.
    }
    throw InvalidListRequest(message: 'The cursor "$cursor" is not valid.');
  }

  /// A `savedAt` as Postgres writes it, which is safe in a query value.
  static final _placeTime = RegExp(
    r'^\d{4,6}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}(\.\d{1,6})?$',
  );

  static String _encodePlace(ListPlace place) =>
      base64Url.encode(utf8.encode(jsonEncode([place.saved, place.key])));

  /// Merges [states] into the stored links and returns the merged state of
  /// each, in request order (M11-AC5 to M11-AC9).
  ///
  /// Throws [InvalidUpdateRequest], and changes nothing, when there are
  /// more than [maxUpdateBatch] states or one of them is not valid. Throws
  /// [LinkQuotaExceeded], and changes nothing, when the states add more
  /// live links than they delete and the account is then above its link
  /// limit (GH40-AC8).
  Future<List<LinkStateData>> update(
    Session session,
    List<LinkStateData> states,
  ) async {
    if (states.length > maxUpdateBatch) {
      throw InvalidUpdateRequest(
        message:
            'An update takes at most $maxUpdateBatch states, '
            'not ${states.length}.',
      );
    }
    final now = DateTime.now().toUtc();
    final parsed = <LinkState>[];
    for (final (index, data) in states.indexed) {
      try {
        parsed.add(data.toState().clampTo(now, slack: clockSlack));
      } on FormatException catch (error) {
        throw InvalidUpdateRequest(message: 'State $index: ${error.message}');
      } on ArgumentError catch (error) {
        throw InvalidUpdateRequest(message: 'State $index: ${error.message}');
      }
    }
    final merged = await _withinQuota(
      session,
      'update',
      (store) => store.mergeAll(parsed),
    );
    return [for (final state in merged) state.toData()];
  }

  /// Returns the states that changed after [cursor], tombstones included,
  /// in change order, at most [limit] (M11-AC10). The cursor and limit
  /// and build rules are those of [list].
  ///
  /// With [omit], each state has its `customAttributes` without those
  /// namespaces (GH77-AC59). The clocks do not change. A client that shows
  /// no data of a namespace, such as the phone with `goodlinks`, asks for
  /// this, and its page is much smaller.
  ///
  /// Throws [InvalidListRequest] when [omit] has more than [maxOmit] names
  /// or a name that is not a namespace name (GH77-AC60).
  Future<ChangePage> changes(
    Session session,
    String? cursor,
    int limit, {
    String? build,
    List<String>? omit,
  }) async {
    _checkBuild(build);
    final names = omit ?? const <String>[];
    if (names.length > maxOmit) {
      throw InvalidListRequest(
        message: 'omit takes at most $maxOmit names, not ${names.length}.',
      );
    }
    if (!names.every(customAttributesNamespace.hasMatch)) {
      throw InvalidListRequest(
        message: 'omit has a name that is not a namespace name.',
      );
    }
    final store = _store(session);
    final after = await _checkFeedRequest(store, cursor, limit);
    final rows = await store.feed(
      after: after,
      limit: limit + 1,
      includeDeleted: true,
      omit: names,
    );
    final page = rows.take(limit).toList();
    return ChangePage(
      states: [for (final row in page) row.toState().toData()],
      cursor: _encodeCursor(page.isEmpty ? after : page.last.row.changeSeq),
      hasMore: rows.length > limit,
    );
  }

  /// Returns the feed position of [cursor] after the checks of M4-AC11.
  Future<int> _checkFeedRequest(
    PostgresLinkStore store,
    String? cursor,
    int limit,
  ) async {
    if (limit < 1 || limit > maxListLimit) {
      throw InvalidListRequest(
        message: 'The limit must be between 1 and $maxListLimit, not $limit.',
      );
    }
    final after = cursor == null ? 0 : _decodeCursor(cursor);
    if (after > await store.lastIssuedId()) {
      throw InvalidListRequest(message: 'The cursor "$cursor" is not valid.');
    }
    return after;
  }
}

/// Throws [ClientUpdateRequired] when the server does not serve [build].
void _checkBuild(String? build) {
  final refusal = ClientVersions.current.refusal(build);
  if (refusal == null) return;
  throw ClientUpdateRequired(
    message: refusal.message,
    minimumVersion: refusal.minimumVersion,
  );
}

/// The store of the account and client that the authentication handler
/// found for the token.
PostgresLinkStore _store(Session session) {
  final info = session.authenticated!;
  return PostgresLinkStore(
    session,
    accountId: UuidValue.withValidation(info.userIdentifier),
    clientId: UuidValue.withValidation(info.authId),
    maxLinks: LinkQuota.current.maxLinks,
  );
}

/// Runs the [write] of the endpoint method [method]. A write that the link
/// limit refuses becomes the protocol's [LinkQuotaExceeded], with one log
/// line (GH40-AC13, AC15).
Future<T> _withinQuota<T>(
  Session session,
  String method,
  Future<T> Function(PostgresLinkStore store) write,
) async {
  final store = _store(session);
  try {
    return await write(store);
  } on LinkQuotaExceededException catch (refusal) {
    LinkQuota.current.refused(
      refusal,
      account: store.accountId,
      client: store.clientId,
      method: method,
    );
    throw LinkQuotaExceeded(
      message: refusal.message,
      limit: refusal.limit,
      liveLinks: refusal.liveLinks,
    );
  }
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
