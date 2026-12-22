import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'article_store.dart';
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
  RestorePlan._(
    this.groups,
    this.writes,
    this.notValid,
    this.tooLarge,
    this.articleWrites,
    this.articles,
    this.readText,
  );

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

  /// The backup articles to send, with `onlyIfMissing` (GH-41 step 3):
  /// one for each [RestoreArticles.add].
  final List<BackupArticleRef> articleWrites;

  /// The counts of the backup articles.
  final RestoreArticles articles;

  /// Reads the Markdown of one backup article, for [applyRestore].
  final Future<String> Function(BackupArticleRef article)? readText;

  int count(RestoreGroup group) =>
      groups.values.where((value) => value == group).length;

  /// The counts, with no link data.
  Map<String, Object> toJson() => {
    for (final group in RestoreGroup.values) group.name: count(group),
    'notValid': notValid,
    'tooLarge': tooLarge,
    'articles': articles.toJson(),
  };
}

/// The backup articles of a [RestorePlan], in four groups (GH41-AC46).
final class RestoreArticles {
  const RestoreArticles({
    this.add = 0,
    this.kept = 0,
    this.noLink = 0,
    this.unsupported = 0,
  });

  /// The link is live after the restore and has no article: the restore
  /// sends the backup text.
  final int add;

  /// The link has an article. It stays: it can be newer than the backup.
  final int kept;

  /// The link is not live after the restore: it is deleted, or the backup
  /// has no valid link with the key.
  final int noLink;

  /// The server has no article store, so nothing is sent.
  final int unsupported;

  Map<String, int> toJson() => {
    'add': add,
    'kept': kept,
    'noLink': noLink,
    if (unsupported > 0) 'unsupported': unsupported,
  };
}

/// The result of [applyRestore].
final class RestoreResult {
  const RestoreResult(
    this.written, {
    this.articlesStored = 0,
    this.articlesKept = 0,
    this.articlesNotFound = 0,
  });

  /// The states that the server took.
  final int written;

  /// The article texts that the server stored.
  final int articlesStored;

  /// The articles that the server kept, because the link had a text when
  /// the write came.
  final int articlesKept;

  /// The articles whose link was not live when the write came.
  final int articlesNotFound;
}

/// Sorts each backup record into a group against the [account] states,
/// tombstones included (GH72-AC2 to AC5). [now] is the clock of a merge.
///
/// [articles] are the articles of the backup, and [accountArticles] the
/// keys of the articles that the account has. Null means that the server
/// has no article store.
RestorePlan planRestore({
  required List<Object?> records,
  required Iterable<LinkState> account,
  required DateTime now,
  List<BackupArticleRef> articles = const [],
  Set<String>? accountArticles = const {},
  Future<String> Function(BackupArticleRef article)? readText,
}) {
  final stored = {for (final state in account) state.key: state};
  final read = [for (final record in records) _read(record)];
  // GH102-AC7: a later rule of normalizeUrl can give a link a new key. The
  // key of the record then finds its article, and also its link when the
  // account still has only the old key.
  final keptKeys = <String, String>{};
  for (final (:link, :oldKey) in read.nonNulls) {
    if (!stored.containsKey(link.normalizedUrl) && stored.containsKey(oldKey)) {
      keptKeys.putIfAbsent(link.normalizedUrl, () => oldKey);
    }
  }
  final keyOf = <String, String>{};
  final backup = <String, Link>{};
  var notValid = 0;
  for (final record in read) {
    if (record == null) {
      notValid++;
      continue;
    }
    final key = keptKeys[record.link.normalizedUrl];
    final link = key == null
        ? record.link
        : record.link.copyWith(normalizedUrl: key);
    keyOf[record.oldKey] = link.normalizedUrl;
    // GH72-AC3: two records with one key become one link.
    final earlier = backup[link.normalizedUrl];
    backup[link.normalizedUrl] = earlier == null
        ? link
        : _withAttributes(earlier, link.customAttributes) ?? earlier;
  }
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
  final articleWrites = <BackupArticleRef>[];
  var kept = 0;
  var noLink = 0;
  final withArticle = <String>{};
  for (final old in articles) {
    final article = BackupArticleRef(
      keyOf[old.normalizedUrl] ?? old.normalizedUrl,
      old.source,
      old.name,
    );
    final group = groups[article.normalizedUrl];
    if (group == null || group == RestoreGroup.deleted) {
      noLink++;
    } else if (accountArticles != null &&
        accountArticles.contains(article.normalizedUrl)) {
      kept++;
    } else if (!withArticle.add(article.normalizedUrl)) {
      // Two records became one link, which keeps the first article.
      kept++;
    } else {
      articleWrites.add(article);
    }
  }
  return RestorePlan._(
    Map.unmodifiable(groups),
    List.unmodifiable(writes),
    notValid,
    tooLarge,
    List.unmodifiable(accountArticles == null ? const [] : articleWrites),
    accountArticles == null
        ? RestoreArticles(noLink: noLink, unsupported: articleWrites.length)
        : RestoreArticles(
            add: articleWrites.length,
            kept: kept,
            noLink: noLink,
          ),
    readText,
  );
}

/// Reads every state of the account from [backend] and plans the restore
/// of [records].
///
/// When [articles] is not empty, it reads the article keys of the account
/// from [store]. A server with no article store gives a plan that sends
/// no article.
Future<RestorePlan> readAccountAndPlan(
  SyncBackend backend,
  List<Object?> records, {
  required DateTime now,
  List<BackupArticleRef> articles = const [],
  ArticleStore? store,
  Future<String> Function(BackupArticleRef article)? readText,
}) async {
  final account = await pullAllChanges(backend);
  Set<String>? accountArticles = const {};
  if (articles.isNotEmpty) {
    try {
      accountArticles = store == null
          ? null
          : (await readAllArticleHashes(store)).keys.toSet();
    } on ArticlesUnsupported {
      accountArticles = null;
    }
  }
  return planRestore(
    records: records,
    account: account.states,
    now: now,
    articles: articles,
    accountArticles: accountArticles,
    readText: readText,
  );
}

/// Sends the [RestorePlan.writes] of [plan] (GH72-AC6). A failed call
/// throws; the states of earlier calls stay, and a second restore
/// finishes the work.
///
/// Then it sends the [RestorePlan.articleWrites] to [store], with
/// `onlyIfMissing`, so a text that came after the plan stays
/// (GH41-AC46). [readText] gives the Markdown of one backup article; it
/// defaults to [RestorePlan.readText]. It
/// sends at most [ArticleStore.maxBatch] articles and
/// [ArticleStore.maxBatchBytes] of text in one call.
Future<RestoreResult> applyRestore(
  SyncBackend backend,
  RestorePlan plan, {
  ArticleStore? store,
  Future<String> Function(BackupArticleRef article)? readText,
}) async {
  final written = plan.writes.isEmpty
      ? 0
      : (await backend.pushStates(plan.writes)).length;
  readText ??= plan.readText;
  if (plan.articleWrites.isEmpty || store == null || readText == null) {
    return RestoreResult(written);
  }
  var stored = 0;
  var kept = 0;
  var notFound = 0;
  final batch = <ArticleText>[];
  var batchBytes = 0;
  Future<void> send() async {
    if (batch.isEmpty) return;
    for (final result in await store.putArticles(
      List.of(batch),
      onlyIfMissing: true,
    )) {
      switch (result) {
        case ArticlePutResult.stored:
          stored++;
        case ArticlePutResult.kept || ArticlePutResult.unchanged:
          kept++;
        case ArticlePutResult.notFound:
          notFound++;
      }
    }
    batch.clear();
    batchBytes = 0;
  }

  for (final article in plan.articleWrites) {
    final text = await readText(article);
    final bytes = utf8.encode(text).length;
    if (batch.length == ArticleStore.maxBatch ||
        (batch.isNotEmpty && batchBytes + bytes > ArticleStore.maxBatchBytes)) {
      await send();
    }
    batch.add(ArticleText(article.normalizedUrl, article.source, text));
    batchBytes += bytes;
  }
  await send();
  return RestoreResult(
    written,
    articlesStored: stored,
    articlesKept: kept,
    articlesNotFound: notFound,
  );
}

/// The link of [record] with the key `normalizeUrl(url)`, and the key that
/// the record has, or null when the record is not a valid link.
({Link link, String oldKey})? _read(Object? record) {
  if (record is! Map) return null;
  try {
    final link = Link.fromJson(record.cast<String, Object?>());
    return (
      link: link.copyWith(normalizedUrl: normalizeUrl(link.url)),
      oldKey: link.normalizedUrl,
    );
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
