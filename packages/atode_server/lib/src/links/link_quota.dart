import 'dart:convert';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

/// The variable that sets the most live links of one account (GH40-AC1).
const maxLinksVariable = 'ATODE_MAX_LINKS_PER_ACCOUNT';

/// The limit when [maxLinksVariable] is not set. It has room for the
/// owner's 148,120 GoodLinks links (#32).
const defaultMaxLinks = 250000;

/// Reads [maxLinksVariable]. An unset or empty variable gives
/// [defaultMaxLinks]. Throws [StateError] that names the variable when the
/// value is not a positive whole number (GH40-AC1).
int readMaxLinks(Map<String, String> environment) {
  final value = environment[maxLinksVariable]?.trim();
  if (value == null || value.isEmpty) return defaultMaxLinks;
  final number = int.tryParse(value);
  if (number == null || number < 1) {
    throw StateError(
      '$maxLinksVariable must be a positive whole number. It is "$value".',
    );
  }
  return number;
}

/// A write that would take an account above its link limit. The store
/// throws it and stores nothing from the call.
final class LinkQuotaExceededException implements Exception {
  const LinkQuotaExceededException({
    required this.limit,
    required this.liveLinks,
    required this.added,
  });

  /// The most live links the account can hold.
  final int limit;

  /// The live links of the account before the call.
  final int liveLinks;

  /// The net number of live links the call adds.
  final int added;

  String get message =>
      'The account holds at most $limit links. It has $liveLinks, and this '
      'call adds $added. Nothing was stored.';

  @override
  String toString() => 'LinkQuotaExceededException: $message';
}

/// The link limit of the server and its log lines (GH-40).
final class LinkQuota {
  LinkQuota({
    required this.maxLinks,
    void Function(String line)? log,
    DateTime Function()? clock,
  }) : _log = log ?? stdout.writeln,
       _clock = clock ?? DateTime.now;

  /// The limit the endpoints use. [startServer] sets it from the
  /// environment, and a test sets a small one.
  static LinkQuota current = LinkQuota(maxLinks: defaultMaxLinks);

  /// How long an account gets no second refusal line (GH40-AC15).
  static const refusalLogInterval = Duration(minutes: 10);

  /// The most accounts whose last refusal line the server remembers.
  static const _maxRemembered = 10000;

  /// The most live links of an account that has no limit of its own.
  final int maxLinks;

  final void Function(String line) _log;
  final DateTime Function() _clock;
  final _lastRefusalLine = <UuidValue, DateTime>{};

  /// Writes the `link_quota_refused` line of [refusal], at most once for
  /// each account in [refusalLogInterval].
  void refused(
    LinkQuotaExceededException refusal, {
    required UuidValue account,
    required UuidValue client,
    required String method,
  }) {
    final now = _clock();
    final last = _lastRefusalLine[account];
    if (last != null && now.difference(last) < refusalLogInterval) return;
    if (_lastRefusalLine.length >= _maxRemembered) _lastRefusalLine.clear();
    _lastRefusalLine[account] = now;
    _log(
      jsonEncode({
        'event': 'link_quota_refused',
        'account': account.uuid,
        'client': client.uuid,
        'liveLinks': refusal.liveLinks,
        'limit': refusal.limit,
        'method': method,
      }),
    );
  }

  /// Writes the `link_count` line of one account (GH40-AC14).
  void count({
    required UuidValue account,
    required int liveLinks,
    required int deleted,
    required int limit,
  }) => _log(
    jsonEncode({
      'event': 'link_count',
      'account': account.uuid,
      'liveLinks': liveLinks,
      'deleted': deleted,
      'limit': limit,
    }),
  );
}

/// Writes one `link_count` line for each account, with its live links, its
/// tombstones, and its limit (GH40-AC14). The lines hold ids and numbers
/// only.
Future<void> logLinkCounts(Session session, LinkQuota quota) async {
  final rows = await session.db.unsafeQuery(
    'SELECT a.id::text, a."maxLinks", '
    'count(l.id) FILTER (WHERE l."deletedAt" IS NULL), '
    'count(l.id) FILTER (WHERE l."deletedAt" IS NOT NULL) '
    'FROM account a LEFT JOIN link l ON l."accountId" = a.id '
    'GROUP BY a.id ORDER BY a.id',
  );
  for (final row in rows) {
    quota.count(
      account: UuidValue.withValidation(row[0]! as String),
      liveLinks: row[2]! as int,
      deleted: row[3]! as int,
      limit: row[1] as int? ?? quota.maxLinks,
    );
  }
}
