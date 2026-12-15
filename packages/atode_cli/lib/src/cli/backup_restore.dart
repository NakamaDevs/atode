part of 'runner.dart';

void _restoreOptions(ArgParser parser) => parser
  ..addFlag(
    'dry-run',
    negatable: false,
    help: 'Print the plan, and write nothing.',
  )
  ..addFlag('yes', negatable: false, help: 'Write the plan with no question.');

/// `atode backup` and `atode restore` (#72).
extension _BackupRestore on _Run {
  /// Writes a backup of the local copy into a folder (GH72-AC9).
  Future<int> backup() async {
    final folder = one('<folder>');
    final result = await service.backupTo(
      Directory(folder),
      device: 'cli-$profile',
      appVersion: atodeVersion,
    );
    switch (result) {
      case BackupWritten(:final name, :final path, :final linkCount):
        emit(
          'Backup written: $path ($linkCount '
          '${linkCount == 1 ? 'link' : 'links'}).',
          {
            'backup': {'name': name, 'path': path, 'linkCount': linkCount},
          },
        );
        return ExitCodes.success;
      case BackupFailed(:final reason):
        throw _Failure(ExitCodes.internal, 'backup_failed', reason);
    }
  }

  /// Shows the plan of a restore, asks, and writes it (GH72-AC10).
  Future<int> restore() async {
    final folder = one('<backup folder>');
    final dryRun = args.flag('dry-run');
    if (this.json && !dryRun && !args.flag('yes')) {
      throw _usage('atode restore: with --json, a restore needs --yes.');
    }
    final RestorePlan plan;
    try {
      plan = await service.planRestoreFrom(Directory(folder));
    } on NoBackupHere catch (error) {
      throw _Failure(ExitCodes.notFound, 'no_backup', '$error');
    } on BackupDamaged catch (error) {
      throw _Failure(ExitCodes.usage, 'backup_damaged', '$error');
    } on NotSignedInException {
      rethrow;
    } on Object catch (error) {
      throw ServerException(describeSyncError(error));
    }
    final counts = plan.toJson();
    final text = [
      'Restore plan for $folder:',
      '  Add: ${counts['add']}',
      '  Merge: ${counts['merge']} (customAttributes only)',
      '  Same: ${counts['same']}',
      '  Deleted in the account, stays deleted: ${counts['deleted']}',
      '  Not valid, skipped: ${counts['notValid']}',
      if (plan.tooLarge > 0)
        '  Too large to merge, kept as they are: ${plan.tooLarge}',
      if (plan.articles case final a
          when a.add + a.kept + a.noLink + a.unsupported > 0)
        '  Articles: ${a.add} to add, ${a.kept} kept (the account has a '
            'text), ${a.noLink} with no live link'
            '${a.unsupported > 0 ? ', ${a.unsupported} not sent (the server '
                      'has no article store)' : ''}',
    ].join('\n');
    final changes = plan.writes.length + plan.articleWrites.length;
    if (dryRun || changes == 0) {
      emit(changes == 0 ? '$text\nNothing to restore.' : text, {
        'plan': counts,
        'written': 0,
      });
      return ExitCodes.success;
    }
    if (!args.flag('yes')) {
      io.err.writeln(text);
      final links = plan.writes.length;
      final articles = plan.articleWrites.length;
      final answer = await io.readLine(
        'Type "yes" to write $links ${links == 1 ? 'link' : 'links'}'
        '${articles > 0 ? ' and $articles '
                  '${articles == 1 ? 'article' : 'articles'}' : ''} '
        'to the account: ',
      );
      if (answer?.trim().toLowerCase() != 'yes') {
        throw const _Failure(
          ExitCodes.usage,
          'not_confirmed',
          'The restore did not start. Answer "yes", or give --yes.',
        );
      }
    }
    final RestoreResult result;
    try {
      result = await service.applyRestorePlan(plan);
    } on NotSignedInException {
      rethrow;
    } on Object catch (error) {
      throw ServerException(describeSyncError(error));
    }
    final articles = plan.articleWrites.isEmpty
        ? ''
        : ' Articles: ${result.articlesStored} stored, '
              '${result.articlesKept} kept, ${result.articlesNotFound} with '
              'no live link.';
    emit(
      '${this.json ? '' : '$text\n'}Restored: ${result.written} '
      '${result.written == 1 ? 'link' : 'links'} written.$articles',
      {
        'plan': counts,
        'written': result.written,
        if (plan.articleWrites.isNotEmpty)
          'articles': {
            'stored': result.articlesStored,
            'kept': result.articlesKept,
            'notFound': result.articlesNotFound,
          },
      },
    );
    return ExitCodes.success;
  }
}
