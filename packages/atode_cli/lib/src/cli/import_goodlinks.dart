part of 'runner.dart';

/// The exit code of an import that Ctrl-C stopped (GH39-AC33).
const importInterruptedExitCode = 130;

void _importOptions(ArgParser parser) => parser
  ..addFlag(
    'dry-run',
    negatable: false,
    help: 'Read and count the library, and send nothing.',
  )
  ..addFlag(
    'restart',
    negatable: false,
    help: 'Forget the checkpoint and read from the first link.',
  )
  ..addFlag(
    'yes',
    negatable: false,
    help: 'Start a real import with no question.',
  )
  ..addFlag(
    'show-skipped',
    negatable: false,
    help: 'Print the GoodLinks ID of each skipped link.',
  )
  ..addFlag('quiet', negatable: false, help: 'Print no progress.')
  ..addFlag(
    'articles',
    defaultsTo: true,
    help:
        'Read the cached article text of each link and send it. GoodLinks '
        'never downloads: the import uses --auto-download false.',
  )
  ..addFlag(
    'skip-stored-articles',
    negatable: false,
    help:
        'Do not read the article of a link that already has one on the '
        'server. The server keeps that text.',
  )
  ..addOption(
    'batch-size',
    valueHelp: '1-100',
    help: 'The most links in one call to the server. Default: 100.',
  )
  ..addOption(
    'page-size',
    valueHelp: '1-1000',
    help: 'The links in one GoodLinks request. Default: 1000.',
  )
  ..addOption(
    'goodlinks-bin',
    valueHelp: 'path',
    help: 'The goodlinks CLI. Default: the one in GoodLinks.app.',
  )
  ..addOption(
    'goodlinks-retries',
    valueHelp: 'n',
    help: 'The tries for one GoodLinks request. Default: 10.',
  )
  ..addOption(
    'goodlinks-pause',
    valueHelp: 'seconds',
    help: 'The wait between two tries. Default: 15.',
  );

extension _ImportGoodLinks on _Run {
  int _number(String option, int fallback, int least, int most) {
    final text = args.option(option);
    if (text == null) return fallback;
    final value = int.tryParse(text);
    if (value == null || value < least || value > most) {
      throw _usage(
        'atode import goodlinks: --$option takes a number from $least to '
        '$most.',
      );
    }
    return value;
  }

  Future<int> importGoodLinks() async {
    if (args.rest.length != 1 || args.rest.single != 'goodlinks') {
      throw _usage(
        'atode import takes the name of a source. The one source is '
        '"goodlinks": atode import goodlinks.',
      );
    }
    final dryRun = args.flag('dry-run');
    final skipStored = args.flag('skip-stored-articles');
    if (skipStored && (dryRun || !args.flag('articles'))) {
      throw _usage(
        'atode import goodlinks: --skip-stored-articles needs a real import '
        'with articles. Remove --dry-run or --no-articles.',
      );
    }
    final quiet = args.flag('quiet') || this.json;
    final batchSize = _number('batch-size', 100, 1, 100);
    final pageSize = _number('page-size', 1000, 1, 1000);
    final tries = _number('goodlinks-retries', 10, 1, 100);
    final pause = _number('goodlinks-pause', 15, 0, 3600);

    // GoodLinks has its CLI only on macOS. A path given by hand is used on
    // any system, which is how the tests give their fake.
    final override = args.option('goodlinks-bin');
    final executable = override == null && io.operatingSystem != 'macos'
        ? null
        : findGoodLinks(
            environment: io.environment,
            exists: io.fileExists,
            override: override,
          );
    if (executable == null) {
      throw const _Failure(
        ExitCodes.usage,
        'no_goodlinks',
        'The goodlinks CLI is not on this computer. The import needs '
            'GoodLinks for macOS 4.1 or later, with Settings → API turned '
            'on. Give another path with --goodlinks-bin.',
      );
    }
    final folder = service.folder;
    if (folder == null) {
      throw const _Failure(
        ExitCodes.internal,
        'no_folder',
        'This profile has no folder for the checkpoint of an import.',
      );
    }

    // No token: stop before the first goodlinks request (GH39-AC41).
    final ({String serverUrl, String credential, AtodeApi api}) target;
    try {
      target = await service.openApi();
    } on NotSignedInException {
      throw const _Failure(
        ExitCodes.signIn,
        'not_signed_in',
        'Not signed in. Run "atode login" and '
            'then the import again.',
      );
    }

    var stop = false;
    final stopSignal = Completer<void>();
    // A wait ends at once on Ctrl-C: a backoff can be minutes long.
    Future<void> delay(Duration wait) =>
        Future.any([io.delay(wait), stopSignal.future]);
    StreamSubscription<void>? interrupts;
    try {
      final cli = GoodLinksCli(
        (arguments, timeout) => io.runProgram(executable, arguments, timeout),
        tries: tries,
        pause: Duration(seconds: pause),
        delay: delay,
        stopped: () => stop,
      );
      final importer = GoodLinksImport(
        pager: GoodLinksPager(cli, pageSize: pageSize),
        cli: cli,
        files: ImportFiles(folder),
        server: target.serverUrl,
        credential: target.credential,
        sender: dryRun
            ? null
            : ImportSender(
                ServerImportSink(target.api),
                namespace: goodLinksNamespace,
                batchSize: batchSize,
                clock: io.clock,
                random: io.random,
                delay: delay,
                stopped: () => stop,
              ),
        highlights: () => readGoodLinksHighlights(cli),
        articles: args.flag('articles'),
        storedArticles: skipStored
            ? () => _storedArticles(target.api.articles)
            : null,
        clock: io.clock,
        stopped: () => stop,
        onProgress: quiet
            ? null
            : (counts, reachedAt) => io.err.writeln(
                'page ${counts.pages}: ${counts.read} read, '
                '${dryRun ? '${counts.toSend} to send' : '${counts.created + counts.alreadyStored} sent'}'
                '${reachedAt == null ? '' : ', reached ${goodLinksTime(reachedAt).substring(0, 10)}'}',
              ),
      );
      // --restart deletes the checkpoint later, under the lock and after
      // the question, so a "no" loses nothing.
      final restart = args.flag('restart');
      final checkpoint = !restart && await _checkpointOrFail(importer);
      if (!dryRun) {
        await _checkToken(target.api);
        await _confirm(importer, target.serverUrl, resumed: checkpoint);
      }
      // From here Ctrl-C stops the import cleanly. Before the question it
      // ends the program in the usual way.
      interrupts = io.watchInterrupts().listen((_) {
        if (!stop && !quiet) {
          io.err.writeln('Stopping after the request that runs now.');
        }
        stop = true;
        if (!stopSignal.isCompleted) stopSignal.complete();
      });
      if (!quiet) {
        io.err.writeln(
          dryRun
              ? 'Dry run: reading GoodLinks, sending nothing.'
              : 'Importing to ${target.serverUrl} with the token of profile '
                    '"$profile".',
        );
      }
      final ImportSummary summary;
      try {
        summary = await importer.run(restart: restart);
      } on ImportRunningException {
        throw const _Failure(
          ExitCodes.usage,
          'import_running',
          'An import already runs for this profile. Wait until it ends.',
        );
      }
      return _report(summary);
    } finally {
      await interrupts?.cancel();
      target.api.close();
    }
  }

  /// Whether a checkpoint of a run that did not finish is there. A
  /// checkpoint that this run cannot use stops the command (GH39-AC30).
  Future<bool> _checkpointOrFail(GoodLinksImport importer) async {
    try {
      final checkpoint = await importer.loadCheckpoint();
      return checkpoint != null && checkpoint.finishedAt == null;
    } on CheckpointMismatchException catch (error) {
      throw _Failure(
        ExitCodes.usage,
        'checkpoint_mismatch',
        'The checkpoint of this import is for another '
            '${error.server ? 'server' : 'token'}. To read the library '
            'from the first link for this ${error.server ? 'server' : 'token'}, '
            'run the command with --restart. The server ignores a link '
            'that the account already holds.',
      );
    } on CheckpointSchemaException {
      throw const _Failure(
        ExitCodes.usage,
        'checkpoint_unknown',
        'The checkpoint of this import is from another version of atode. '
            'Use that version, or run the command with --restart.',
      );
    } on FormatException {
      throw const _Failure(
        ExitCodes.usage,
        'checkpoint_damaged',
        'The checkpoint of this import cannot be read. Run the command '
            'with --restart to read the library from the first link.',
      );
    }
  }

  /// One small read call, so a refused token stops the import before the
  /// question and before the first goodlinks request.
  Future<void> _checkToken(AtodeApi api) async {
    try {
      await api.check();
    } on ServerpodClientHttpException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        throw const TokenRefusedException();
      }
      throw ServerException(describeSyncError(error));
    } on Object catch (error) {
      throw ServerException(describeSyncError(error));
    }
  }

  /// Shows where the import writes, and waits for `yes` (owner decision of
  /// 2026-12-09). `--yes` gives the answer on the command line.
  Future<void> _confirm(
    GoodLinksImport importer,
    String serverUrl, {
    required bool resumed,
  }) async {
    if (args.flag('yes')) return;
    if (this.json) {
      throw _usage(
        'atode import goodlinks: with --json, a real import needs --yes.',
      );
    }
    final result = await _dryRunResult(importer);
    io.err.writeln(
      [
        'This import writes to $serverUrl with the token of profile '
            '"$profile".',
        if (resumed) 'It goes on from the checkpoint of the last run.',
        result == null
            ? 'No finished dry run is on record for this server and token. '
                  'Run "atode import goodlinks --dry-run" first to see the '
                  'counts.'
            : 'The last dry run (${result.at}) found ${result.toSend} '
                  'links to send.',
        'The server keeps each link that the account already holds as it '
            'is.',
      ].join('\n'),
    );
    final answer = await io.readLine('Type "yes" to start: ');
    if (answer?.trim().toLowerCase() != 'yes') {
      throw const _Failure(
        ExitCodes.usage,
        'not_confirmed',
        'The import did not start. Answer "yes", or give --yes.',
      );
    }
  }

  Future<({String at, int toSend})?> _dryRunResult(
    GoodLinksImport importer,
  ) async {
    try {
      final json = await importer.files.readJson(importer.files.dryRunResult);
      if (json == null ||
          json['server'] != importer.server ||
          json['credential'] != importer.credential) {
        return null;
      }
      final at = json['finishedAt'];
      final counts = json['counts'];
      if (at is! String || counts is! Map<String, Object?>) return null;
      return (
        at: at.substring(0, 10),
        toSend: ImportCounts.fromJson(counts).toSend,
      );
    } on FormatException {
      return null;
    } on RangeError {
      return null;
    }
  }

  Map<String, Object?> _summaryJson(ImportSummary summary) {
    final counts = summary.counts;
    return {
      'source': 'goodlinks',
      'dryRun': summary.dryRun,
      'end': summary.end.name,
      'resumed': summary.resumed,
      'pages': counts.pages,
      'read': counts.read,
      if (summary.dryRun) 'toSend': counts.toSend,
      if (!summary.dryRun) 'new': counts.created,
      if (!summary.dryRun) 'alreadyStored': counts.alreadyStored,
      'skipped': {
        'notHttp': counts.notHttp,
        'invalid': counts.invalid,
        if (!summary.dryRun) 'refused': counts.refused,
      },
      'suspectDates': counts.suspectDates,
      if (summary.dryRun) 'duplicateUrls': counts.duplicateUrls,
      'highlights': counts.highlights,
      'attributesBytes': counts.attributesBytes,
      if (!summary.dryRun)
        'attributes': {
          'namespace': goodLinksNamespace,
          'updated': counts.attributesUpdated,
          'unchanged': counts.attributesUnchanged,
          'notFound': counts.attributesNotFound,
          'skipped': counts.attributesSkipped,
        },
      if (summary.articles)
        'articles': {
          'found': counts.articlesFound,
          if (!summary.dryRun) 'stored': counts.articlesStored,
          if (!summary.dryRun) 'unchanged': counts.articlesUnchanged,
          'none': counts.articlesNone,
          'tooLarge': counts.articlesTooLarge,
          'unavailable': counts.articlesUnavailable,
          if (summary.skipStoredArticles)
            'skippedStored': counts.articlesSkippedStored,
          if (!summary.dryRun) 'notFound': counts.articlesNotFound,
          'bytes': counts.articleBytes,
        },
      'retries': {
        'goodlinks': summary.goodLinksRetries,
        'server': summary.serverRetries,
      },
      'serverCalls': summary.serverCalls,
      'warnings': summary.warnings,
      if (args.flag('show-skipped'))
        'skippedIds': [
          for (final skipped in summary.skippedIds)
            {'id': _clean(skipped.id), 'reason': skipped.reason.label},
        ],
    };
  }

  /// The normalized URLs of the links that have an article on the
  /// server, read page by page with digests only: no text (GH41-AC51).
  static Future<Set<String>> _storedArticles(ArticleStore store) async {
    final urls = <String>{};
    var after = '';
    while (true) {
      final page = await store.articleHashes(after, 1000);
      for (final hash in page.hashes) {
        urls.add(hash.normalizedUrl);
      }
      if (!page.hasMore || page.hashes.isEmpty) return urls;
      after = page.hashes.last.normalizedUrl;
    }
  }

  static String _size(int bytes) => bytes < 1 << 20
      ? '${(bytes / 1024).toStringAsFixed(1)} KiB'
      : '${(bytes / (1 << 20)).toStringAsFixed(1)} MiB';

  String _summaryText(ImportSummary summary) {
    final counts = summary.counts;
    final state = switch (summary.end) {
      ImportEnd.finished => 'finished',
      ImportEnd.interrupted => 'stopped before the end',
      ImportEnd.failed => 'failed before the end',
    };
    String row(String name, Object value) => '  ${name.padRight(16)}$value';
    return [
      summary.dryRun
          ? 'GoodLinks import, dry run, $state. Nothing was sent.'
          : 'GoodLinks import $state.',
      if (summary.resumed) '  (The counts include the runs before a stop.)',
      row('read:', counts.read),
      if (summary.dryRun) row('to send:', counts.toSend),
      if (!summary.dryRun) row('new:', counts.created),
      if (!summary.dryRun) row('already stored:', counts.alreadyStored),
      row(
        'skipped:',
        summary.dryRun
            ? '${counts.skipped} (not-http ${counts.notHttp}, invalid '
                  '${counts.invalid})'
            : '${counts.skipped} (not-http ${counts.notHttp}, invalid '
                  '${counts.invalid}, refused ${counts.refused})',
      ),
      row('suspect dates:', counts.suspectDates),
      row('highlights:', counts.highlights),
      row('GoodLinks size:', _size(counts.attributesBytes)),
      if (!summary.dryRun)
        row(
          'GoodLinks data:',
          '${counts.attributesUpdated} updated, '
              '${counts.attributesUnchanged} unchanged, '
              '${counts.attributesNotFound} not found (deleted in Atode), '
              '${counts.attributesSkipped} skipped',
        ),
      if (summary.articles && summary.dryRun)
        row(
          'articles:',
          '${counts.articlesFound} to send (${_size(counts.articleBytes)}), '
              '${counts.articlesNone} with no cached text, '
              '${counts.articlesTooLarge} too large, '
              '${counts.articlesUnavailable} with no answer from GoodLinks',
        ),
      if (summary.articles && !summary.dryRun)
        row(
          'articles:',
          '${counts.articlesStored} stored, '
              '${counts.articlesUnchanged} unchanged, '
              '${counts.articlesNotFound} not found, '
              '${counts.articlesNone} with no cached text, '
              '${counts.articlesTooLarge} too large, '
              '${counts.articlesUnavailable} with no answer from GoodLinks'
              '${summary.skipStoredArticles ? ', ${counts.articlesSkippedStored} skipped (stored)' : ''} '
              '(${_size(counts.articleBytes)})',
        ),
      if (summary.dryRun)
        '  URLs that another link of the library already has: '
            '${counts.duplicateUrls}',
      for (final warning in summary.warnings) 'Note: $warning',
      if (args.flag('show-skipped'))
        for (final skipped in summary.skippedIds)
          'skipped ${_clean(skipped.id)} ${skipped.reason.label}',
    ].join('\n');
  }

  /// Prints the summary and gives the exit code.
  int _report(ImportSummary summary) {
    if (summary.end == ImportEnd.finished) {
      emit(_summaryText(summary), _summaryJson(summary));
      return ExitCodes.success;
    }
    const resume = 'The checkpoint is correct. Run the same command to go on.';
    final failure = summary.failure;
    final created = summary.createdInRun;
    final (int exitCode, String code, String message) = switch (failure) {
      GoodLinksException(:final reason, :final tries, :final firstRequest) => (
        ExitCodes.server,
        'goodlinks_failed',
        'GoodLinks gave no answer in $tries tries: $reason. $resume'
            '${firstRequest && tries >= 3 ? ' Check that GoodLinks for macOS runs and that Settings → API is on.' : ''}',
      ),
      ImportSendException(:final cause, :final tries) => switch (cause) {
        SinkQuotaExceeded(:final limit, :final liveLinks) => (
          ExitCodes.server,
          'link_quota_exceeded',
          'The account is at its limit of $limit links: it held $liveLinks '
              'before the last call. This run stored $created new links. '
              'After the limit is raised, run the same command to go on.',
        ),
        SinkUnauthorized() => (
          ExitCodes.signIn,
          'token_refused',
          'The server refused the token. Run "atode login", and '
              'then the same command to go on.',
        ),
        SinkRateLimited() => (
          ExitCodes.server,
          'server_failed',
          'The server answered "too many requests" $tries times in a row. '
              '$resume',
        ),
        SinkUnavailable(:final reason) => (
          ExitCodes.server,
          'server_failed',
          'The server took no batch in $tries tries: $reason. $resume',
        ),
        SinkFailed(:final reason) => (
          ExitCodes.server,
          'server_failed',
          'The import stopped: $reason. $resume',
        ),
        SinkRefusedBatch() => (
          ExitCodes.server,
          'server_failed',
          'The server refused a batch. $resume',
        ),
        SinkArticlesUnsupported() => (
          ExitCodes.server,
          'articles_unsupported',
          'The server has no article store: it is older than server 0.15.0. '
              'Run the same command with --no-articles to import the links '
              'without the article text, or update the server.',
        ),
      },
      _ => (
        importInterruptedExitCode,
        'interrupted',
        'The import stopped on a signal. $resume',
      ),
    };
    if (this.json) {
      throw _Failure(
        exitCode,
        code,
        message,
        extra: {'summary': _summaryJson(summary)},
      );
    }
    // The counts up to the stop go to standard output, as for a run that
    // finished, and the reason goes to standard error.
    io.out.writeln(_summaryText(summary));
    io.err.writeln(message);
    return exitCode;
  }
}
