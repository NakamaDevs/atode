import 'dart:convert';

import 'goodlinks_cli.dart';
import 'goodlinks_mapper.dart';
import 'goodlinks_pager.dart';
import 'import_checkpoint.dart';
import 'import_sender.dart';

/// The checkpoint belongs to another server or to other credentials
/// (GH39-AC30).
final class CheckpointMismatchException implements Exception {
  const CheckpointMismatchException({required this.server});

  /// Whether the server differs; if not, the credentials do.
  final bool server;

  @override
  String toString() => 'CheckpointMismatchException';
}

/// How an import ended.
enum ImportEnd {
  /// It read the last link.
  finished,

  /// A stop signal came (GH39-AC33).
  interrupted,

  /// GoodLinks or the server failed. The same command resumes.
  failed,
}

/// The result of one run. It holds numbers, GoodLinks IDs, and times, and
/// no URL, title, or tag (GH39-AC39).
final class ImportSummary {
  const ImportSummary({
    required this.end,
    required this.dryRun,
    required this.counts,
    required this.resumed,
    required this.skippedIds,
    required this.warnings,
    required this.goodLinksRetries,
    required this.serverRetries,
    required this.serverCalls,
    required this.createdInRun,
    this.articles = false,
    this.articlesForNewLinks = false,
    this.reachedAt,
    this.failure,
  });

  final ImportEnd end;
  final bool dryRun;

  /// Whether the run read the article text (GH-41 step 3).
  final bool articles;

  /// Whether the run read the articles of new links only (GH41-AC52).
  final bool articlesForNewLinks;

  /// The counts since the start of this import, also over a resume.
  final ImportCounts counts;

  /// Whether this run went on from a checkpoint.
  final bool resumed;

  /// The GoodLinks ID and the reason of each link that this run skipped.
  final List<({String id, SkipReason reason})> skippedIds;
  final List<String> warnings;

  /// How many `goodlinks` requests this run sent again.
  final int goodLinksRetries;

  /// How many server calls this run sent again.
  final int serverRetries;
  final int serverCalls;

  /// The links that the server stored as new in this run. After a stop it
  /// can be more than the count of the checkpoint, because it has the
  /// links of the page that did not finish.
  final int createdInRun;

  /// The saved time of the last link that is safe in the checkpoint.
  final DateTime? reachedAt;

  /// Why the run failed: a [GoodLinksException] or an
  /// [ImportSendException].
  final Object? failure;
}

/// One line of progress, after each step of the pager (GH39-AC38).
typedef ImportProgress = void Function(
  ImportCounts counts,
  DateTime? reachedAt,
);

/// Copies a GoodLinks library to an Atode account: reads a page, maps it,
/// sends it, and then writes the checkpoint (GH39 Decision 3). A stop at
/// any point repeats at most one page, and the server ignores a link that
/// it already holds.
///
/// It keeps in memory one page, the IDs of one second, and, in a dry run,
/// one 64-bit hash for each normalized URL (GH39-AC40).
/// Links in a row with no article answer that stop the import, because
/// GoodLinks is down (GH41-AC49).
const maxUnavailableInRow = 3;

final class GoodLinksImport {
  GoodLinksImport({
    required this.pager,
    required this.cli,
    required this.files,
    required this.server,
    required this.credential,
    this.sender,
    this.highlights,
    this.articles = false,
    this.knownLinks,
    DateTime Function()? clock,
    this.onProgress,
    bool Function()? stopped,
  }) : _clock = clock ?? DateTime.now,
       _stopped = stopped ?? _never;

  final GoodLinksPager pager;
  final GoodLinksCli cli;
  final ImportFiles files;

  /// Null for a dry run: then no call can reach the server (GH39-AC34).
  final ImportSender? sender;

  /// Reads every highlight of the library, by link ID, at the start of a
  /// run (GH41-AC21). Null reads none.
  final Future<Map<String, List<GoodLinksHighlight>>> Function()? highlights;

  /// Whether the run reads the cached article text of each link with
  /// `link content` and sends it (GH-41 step 3, Decision 14).
  final bool articles;

  /// Reads the normalized URLs of the live links on the server. An import
  /// with it reads the article only of a link that the server did not have
  /// at the start of the import (`--articles-for-new-links`, GH41-AC52).
  /// Null reads every article.
  final Future<Set<String>> Function()? knownLinks;

  /// The most bytes of UTF-8 Markdown of one article (GH-41 Decision 12).
  static const maxArticleBytes = 1024 * 1024;
  final String server;
  final String credential;
  final DateTime Function() _clock;
  final ImportProgress? onProgress;
  final bool Function() _stopped;

  static bool _never() => false;

  bool get dryRun => sender == null;

  String get _checkpointPath =>
      dryRun ? files.dryRunCheckpoint : files.checkpoint;

  /// Reads the checkpoint of this kind of run, or null when there is none.
  ///
  /// Throws [CheckpointMismatchException], [CheckpointSchemaException], or
  /// [FormatException].
  Future<ImportCheckpoint?> loadCheckpoint() async {
    final json = await files.readJson(_checkpointPath);
    if (json == null) return null;
    final checkpoint = ImportCheckpoint.fromJson(json);
    if (checkpoint.server != server) {
      throw const CheckpointMismatchException(server: true);
    }
    if (checkpoint.credential != credential) {
      throw const CheckpointMismatchException(server: false);
    }
    return checkpoint;
  }

  /// Deletes the checkpoint of this kind of run. Call it only when no
  /// import runs; [run] with `restart` does it under the lock.
  Future<void> restart() async {
    await files.delete(_checkpointPath);
    await files.delete(files.knownLinks);
  }

  /// Runs the import under the lock of the profile. With [restart], it
  /// first deletes the checkpoint and reads from the first link
  /// (`--restart`).
  ///
  /// Throws [ImportRunningException] when another import runs, and the
  /// exceptions of [loadCheckpoint]. A failure of GoodLinks or of the
  /// server is not thrown: it is in the summary, with the counts.
  Future<ImportSummary> run({bool restart = false}) => files.locked(() async {
    if (restart) await this.restart();
    return _run();
  });

  Future<ImportSummary> _run() async {
    final now = _clock().toUtc();
    final warnings = <String>[];
    var loaded = await loadCheckpoint();
    if (loaded != null && loaded.beforeAttributes) {
      // An older version sent no GoodLinks namespace, so every link must
      // be read again (GH-41).
      warnings.add(
        'The checkpoint is from a version of atode that did not keep all '
        'GoodLinks data. This run reads the library from the start.',
      );
      loaded = null;
    }
    // A checkpoint of a run that finished keeps its place in the library,
    // and the counts start again (GH39-AC31).
    final resumed = loaded != null && loaded.finishedAt == null;
    var checkpoint = loaded == null
        ? ImportCheckpoint(
            server: server,
            credential: credential,
            startedAt: now,
            updatedAt: now,
          )
        : resumed
        ? loaded
        : ImportCheckpoint(
            server: server,
            credential: credential,
            startedAt: now,
            updatedAt: now,
            cursor: loaded.cursor,
          );

    final skippedIds = <({String id, SkipReason reason})>[];
    final urlHashes = <int>{};
    if (dryRun && resumed) {
      warnings.add(
        'This dry run went on from a checkpoint. The count of URLs that '
        'another link already has covers only the links of this run.',
      );
    }
    var end = ImportEnd.finished;
    Object? failure;

    try {
      final byLink = await highlights?.call() ?? const {};
      final known = articles && knownLinks != null && !dryRun
          ? await _knownLinks(checkpoint.startedAt, resumed)
          : const <int>{};
      var unavailableInRow = 0;
      while (true) {
        if (_stopped()) throw const ImportInterrupted();
        var counts = checkpoint.counts;
        final step = await pager.next(checkpoint.cursor, (links) async {
          final mapped = <ImportItem>[];
          final sources = <GoodLinksLink>[];
          var attributesSkipped = 0;
          var highlightCount = 0;
          var bytes = 0;
          final skipped = <SkipReason, int>{};
          var suspect = 0;
          var duplicates = 0;
          var found = 0;
          var none = 0;
          var tooLarge = 0;
          var unavailable = 0;
          var skippedKnown = 0;
          var textBytes = 0;
          void skip(GoodLinksLink source, SkipReason reason) {
            skipped[reason] = (skipped[reason] ?? 0) + 1;
            skippedIds.add((id: source.id, reason: reason));
          }

          for (final source in links) {
            switch (mapGoodLinksLink(source)) {
              case Skipped(:final reason):
                skip(source, reason);
              case Mapped(:final link, :final suspectDate):
                final ofLink = byLink[source.id] ?? const [];
                final value = goodLinksAttributes(source, ofLink);
                final size = namespaceBytes(goodLinksNamespace, value);
                final fits = size != null;
                if (fits) {
                  highlightCount += ofLink.length;
                  bytes += size;
                } else {
                  attributesSkipped++;
                  skippedIds.add((
                    id: source.id,
                    reason: SkipReason.attributesTooLarge,
                  ));
                }
                String? text;
                if (articles && known.contains(_hash(link.normalizedUrl))) {
                  // The server had this link at the start of the import:
                  // an item with no article changes no article.
                  skippedKnown++;
                } else if (articles) {
                  var answered = true;
                  try {
                    text = await cli.content(source.id);
                    unavailableInRow = 0;
                  } on GoodLinksException {
                    // One link can make GoodLinks time out on each try
                    // (GH41-AC49). Three in a row mean that GoodLinks is
                    // down, so the import stops.
                    if (++unavailableInRow >= maxUnavailableInRow) rethrow;
                    answered = false;
                    unavailable++;
                    skippedIds.add((
                      id: source.id,
                      reason: SkipReason.articleUnavailable,
                    ));
                  }
                  if (!answered) {
                    // The link and its namespace go on with no article.
                  } else if (text == null) {
                    none++;
                  } else {
                    final size = utf8.encode(text).length;
                    if (size > maxArticleBytes) {
                      text = null;
                      tooLarge++;
                      skippedIds.add((
                        id: source.id,
                        reason: SkipReason.articleTooLarge,
                      ));
                    } else {
                      found++;
                      textBytes += size;
                    }
                  }
                }
                mapped.add(ImportItem(link, fits ? value : null, text));
                sources.add(source);
                if (suspectDate) suspect++;
                if (dryRun && !urlHashes.add(_hash(link.normalizedUrl))) {
                  duplicates++;
                }
            }
          }
          final sent = dryRun
              ? SendResult.none
              : await sender!.sendItems(mapped);
          for (final index in sent.refused) {
            skip(sources[index], SkipReason.refused);
          }
          for (final index in sent.articlesRefused) {
            skippedIds.add((
              id: sources[index].id,
              reason: SkipReason.articleRefused,
            ));
          }
          for (final index in sent.attributesRefused) {
            skippedIds.add((
              id: sources[index].id,
              reason: SkipReason.attributesRefused,
            ));
          }
          counts = counts.add(
            read: links.length,
            toSend: mapped.length - sent.refused.length,
            created: sent.created,
            alreadyStored: sent.alreadyStored,
            suspectDates: suspect,
            duplicateUrls: duplicates,
            skipped: skipped,
            attributesUpdated: sent.attributesUpdated,
            attributesUnchanged: sent.attributesUnchanged,
            attributesNotFound: sent.attributesNotFound,
            attributesSkipped:
                attributesSkipped + sent.attributesRefused.length,
            highlights: highlightCount,
            attributesBytes: bytes,
            articlesFound: found,
            articlesStored: sent.articlesStored,
            articlesUnchanged: sent.articlesUnchanged,
            articlesNone: none,
            articlesTooLarge: tooLarge,
            articlesUnavailable: unavailable,
            articlesSkippedKnown: skippedKnown,
            articlesNotFound: sent.articlesNotFound,
            articleBytes: textBytes,
          );
        });
        if (step.warning != null) warnings.add(step.warning!);
        checkpoint = checkpoint.copyWith(
          cursor: step.cursor,
          counts: counts.add(pages: 1),
          updatedAt: _clock().toUtc(),
        );
        if (!step.hasMore) break;
        await files.writeJson(_checkpointPath, checkpoint.toJson());
        onProgress?.call(checkpoint.counts, checkpoint.cursor.at);
      }
      checkpoint = checkpoint.copyWith(finishedAt: _clock().toUtc());
      if (dryRun) {
        await files.delete(_checkpointPath);
        await files.writeJson(files.dryRunResult, {
          'schema': ImportCheckpoint.schema,
          'server': server,
          'credential': credential,
          'finishedAt': checkpoint.finishedAt!.toIso8601String(),
          'counts': checkpoint.counts.toJson(),
        });
      } else {
        await files.writeJson(_checkpointPath, checkpoint.toJson());
        await files.delete(files.knownLinks);
      }
      onProgress?.call(checkpoint.counts, checkpoint.cursor.at);
    } on ImportInterrupted {
      end = ImportEnd.interrupted;
    } on GoodLinksException catch (error) {
      end = ImportEnd.failed;
      failure = error;
    } on ImportSendException catch (error) {
      end = ImportEnd.failed;
      failure = error;
    }
    return ImportSummary(
      end: end,
      dryRun: dryRun,
      // After a stop, these are the counts of the checkpoint: the links of
      // the page that did not finish are read again by the next run.
      counts: checkpoint.counts,
      resumed: resumed,
      skippedIds: skippedIds,
      warnings: warnings,
      goodLinksRetries: cli.retried,
      serverRetries: sender?.retries ?? 0,
      serverCalls: sender?.calls ?? 0,
      createdInRun: sender?.created ?? 0,
      articles: articles,
      articlesForNewLinks: articles && knownLinks != null,
      reachedAt: checkpoint.cursor.at,
      failure: failure,
    );
  }

  /// FNV-1a, 64 bits, of the UTF-8 bytes of [text].
  /// The hashes of the links that the server had at the start of the
  /// import that started at [startedAt]. A run that goes on reads them from
  /// the file of the first run; otherwise they come from the server.
  Future<Set<int>> _knownLinks(DateTime startedAt, bool resumed) async {
    final stamp = startedAt.toUtc().toIso8601String();
    final saved = resumed ? await files.readJson(files.knownLinks) : null;
    if (saved != null && saved['startedAt'] == stamp) {
      return {
        for (final hex in saved['hashes']! as List<Object?>)
          int.parse(hex! as String, radix: 16),
      };
    }
    final hashes = {for (final url in await knownLinks!()) _hash(url)};
    await files.writeJson(files.knownLinks, {
      'startedAt': stamp,
      'hashes': [for (final hash in hashes) hash.toRadixString(16)],
    });
    return hashes;
  }

  static int _hash(String text) {
    var hash = 0xcbf29ce484222325;
    for (final byte in utf8.encode(text)) {
      hash ^= byte;
      hash *= 0x100000001b3;
    }
    return hash;
  }
}
