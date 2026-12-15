import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'backup_format.dart';

/// A backup that fails the manifest check (GH72-AC1). Nothing was read.
final class BackupDamaged implements Exception {
  BackupDamaged(Iterable<String> problems)
    : problems = List.unmodifiable(problems);

  final List<String> problems;

  @override
  String toString() => 'The backup is damaged: ${problems.join(' ')}';
}

/// The records of `links.json` of a backup folder with [files].
///
/// Throws [BackupDamaged] when the manifest check fails.
List<Object?> readBackupRecords(Map<String, List<int>> files) {
  final problems = checkBackup(files);
  if (problems.isNotEmpty) throw BackupDamaged(problems);
  final links = jsonDecode(utf8.decode(files[linksFile]!));
  if (links is! List) throw BackupDamaged(['$linksFile is not a list.']);
  return links;
}

/// The group of one backup link in a [RestorePlan] (GH72-AC2).
enum RestoreGroup {
  /// The account has no link with the key.
  add,

  /// The account has the live link, and the namespace rule changes its
  /// `customAttributes`.
  merge,

  /// The account has the live link, and nothing changes.
  same,

  /// The account has a tombstone. The link stays deleted.
  deleted,
}

/// What a restore will change. It writes nothing until [applyRestore].
final class RestorePlan {
  RestorePlan._(this.groups, this.writes, this.notValid, this.tooLarge);

  /// The group of each valid backup link, by its normalized URL, in the
  /// order of the backup.
  final Map<String, RestoreGroup> groups;

  /// The states to send: one for each link in [RestoreGroup.add] and
  /// [RestoreGroup.merge].
  final List<LinkState> writes;

  /// The records that are not a valid link.
  final int notValid;

  /// The links whose merged `customAttributes` break a limit of GH-41.
  /// They are in [RestoreGroup.same].
  final int tooLarge;

  int count(RestoreGroup group) =>
      groups.values.where((value) => value == group).length;

  /// The counts, with no link data.
  Map<String, int> toJson() => {
    for (final group in RestoreGroup.values) group.name: count(group),
    'notValid': notValid,
    'tooLarge': tooLarge,
  };
}

/// The result of [applyRestore].
final class RestoreResult {
  const RestoreResult(this.written);

  /// The states that the server took.
  final int written;
}

/// Sorts each backup record into a group against the [account] states,
/// tombstones included (GH72-AC2 to AC5). [now] is the clock of a merge.
RestorePlan planRestore({
  required List<Object?> records,
  required Iterable<LinkState> account,
  required DateTime now,
}) {
  final backup = <String, Link>{};
  var notValid = 0;
  for (final record in records) {
    final link = _read(record);
    if (link == null) {
      notValid++;
      continue;
    }
    // GH72-AC3: two records with one key become one link.
    final earlier = backup[link.normalizedUrl];
    backup[link.normalizedUrl] = earlier == null
        ? link
        : _withAttributes(earlier, link.customAttributes) ?? earlier;
  }
  final stored = {for (final state in account) state.key: state};
  final groups = <String, RestoreGroup>{};
  final writes = <LinkState>[];
  var tooLarge = 0;
  for (final MapEntry(key: key, value: link) in backup.entries) {
    final current = stored[key];
    if (current == null) {
      groups[key] = RestoreGroup.add;
      writes.add(LinkState.created(link));
    } else if (current.isDeleted) {
      groups[key] = RestoreGroup.deleted;
    } else {
      final merged = _withAttributes(current.link, link.customAttributes);
      if (merged == null) tooLarge++;
      if (merged == null ||
          _same(merged.customAttributes, current.link.customAttributes)) {
        groups[key] = RestoreGroup.same;
      } else {
        groups[key] = RestoreGroup.merge;
        writes.add(
          current.copyWith(
            link: merged,
            attributesChangedAt:
                now.toUtc().isBefore(current.attributesChangedAt)
                ? current.attributesChangedAt
                : now.toUtc(),
          ),
        );
      }
    }
  }
  return RestorePlan._(
    Map.unmodifiable(groups),
    List.unmodifiable(writes),
    notValid,
    tooLarge,
  );
}

/// Reads every state of the account from [backend] and plans the restore
/// of [records].
Future<RestorePlan> readAccountAndPlan(
  SyncBackend backend,
  List<Object?> records, {
  required DateTime now,
}) async {
  final account = await pullAllChanges(backend);
  return planRestore(records: records, account: account.states, now: now);
}

/// Sends the [RestorePlan.writes] of [plan] (GH72-AC6). A failed call
/// throws; the states of earlier calls stay, and a second restore
/// finishes the work.
Future<RestoreResult> applyRestore(
  SyncBackend backend,
  RestorePlan plan,
) async {
  if (plan.writes.isEmpty) return const RestoreResult(0);
  final merged = await backend.pushStates(plan.writes);
  return RestoreResult(merged.length);
}

/// The link of [record] with the key `normalizeUrl(url)`, or null when
/// the record is not a valid link.
Link? _read(Object? record) {
  if (record is! Map) return null;
  try {
    final link = Link.fromJson(record.cast<String, Object?>());
    return link.copyWith(normalizedUrl: normalizeUrl(link.url));
  } on Object {
    return null;
  }
}

/// [link] with the namespaces of [incoming] merged by the namespace rule
/// (GH72-AC4), or null when the result breaks a limit of GH-41.
Link? _withAttributes(Link link, Map<String, Object?> incoming) {
  final merged = <String, Object?>{...link.customAttributes};
  for (final MapEntry(key: name, value: value) in incoming.entries) {
    final kept = merged[name];
    if (kept == null || _later(value, kept)) merged[name] = value;
  }
  try {
    return link.copyWith(customAttributes: merged);
  } on ArgumentError {
    return null;
  }
}

/// Whether the namespace value [a] has a later `importedAt` than [b].
/// A value with no time never wins.
bool _later(Object? a, Object? b) {
  final at = _importedAt(a);
  final bt = _importedAt(b);
  return at != null && bt != null && at.isAfter(bt);
}

DateTime? _importedAt(Object? value) {
  if (value is! Map) return null;
  final at = value['importedAt'];
  return at is String ? DateTime.tryParse(at)?.toUtc() : null;
}

bool _same(Map<String, Object?> a, Map<String, Object?> b) =>
    canonicalCustomAttributes(a) == canonicalCustomAttributes(b);
