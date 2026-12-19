import 'dart:async';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import 'account_export.dart';

/// How long the server keeps the file of an export (GH106-AC6).
const exportLifetime = Duration(hours: 24);

/// The most export jobs that run at one time on the server.
const maxRunningExports = 2;

/// The server runs [maxRunningExports] jobs already.
final class ExportsBusy implements Exception {
  const ExportsBusy();
}

/// A ready export file.
typedef ExportFile = ({File file, String name, int bytes, DateTime expiresAt});

/// The export jobs and files of the server (GH-106).
///
/// The state is in memory and the files are in a private folder. A server
/// start deletes the files of the process before it, so a person then
/// starts the export again. An export has no ID: the account names it.
final class AccountExports {
  AccountExports(
    this._folder,
    this._createSession, {
    DateTime Function()? clock,
    void Function(String message)? warn,
  }) : clock = clock ?? DateTime.now,
       _warn = warn ?? stderr.writeln;

  /// The exports that the endpoints use. `startServer` sets it.
  static late AccountExports current;

  /// Makes the exports of the server that listens on [port]. Only one
  /// process can listen there, so each older folder with that port is of a
  /// process that ended.
  static Future<AccountExports> open(
    int port,
    Future<Session> Function() createSession,
  ) async {
    final prefix = 'atode-exports-$port-';
    final parent = Directory.systemTemp;
    await for (final entry in parent.list(followLinks: false)) {
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (entry is! Directory || !name.startsWith(prefix)) continue;
      try {
        await entry.delete(recursive: true);
      } on FileSystemException {
        stderr.writeln('WARNING Could not delete an old export folder.');
      }
    }
    // Only the user of the server can open a folder of createTemp.
    return AccountExports(await parent.createTemp(prefix), createSession);
  }

  final Directory _folder;
  final Future<Session> Function() _createSession;
  final void Function(String message) _warn;

  /// The time now. A test moves it.
  DateTime Function() clock;

  /// Runs after each page of a job. A test changes links here.
  Future<void> Function()? afterPage;

  final _jobs = <UuidValue, _Job>{};

  /// The accounts whose deletion runs.
  final _blocked = <UuidValue>{};
  var _files = 0;

  /// The state of the export of [accountId].
  ExportStatus status(UuidValue accountId) {
    final ready = find(accountId);
    if (ready != null) {
      return ExportStatus(
        state: 'ready',
        links: _jobs[accountId]!.links,
        bytes: ready.bytes,
        expiresAt: ready.expiresAt,
      );
    }
    final job = _jobs[accountId];
    return ExportStatus(
      state: job == null
          ? 'none'
          : job.failed
          ? 'failed'
          : 'running',
      links: job?.links ?? 0,
    );
  }

  /// Starts an export of [accountId]. A running job goes on, and no second
  /// one starts (GH106-AC7). An older file goes.
  ///
  /// Throws [ExportsBusy] when the server runs too many jobs.
  ExportStatus start(UuidValue accountId) {
    final old = _jobs[accountId];
    if (_blocked.contains(accountId)) return ExportStatus(state: 'none');
    if (old == null || !old.running) {
      if (_jobs.values.where((job) => job.running).length >=
          maxRunningExports) {
        throw const ExportsBusy();
      }
      _drop(accountId);
      final job = _Job(File('${_folder.path}/${++_files}.zip'));
      _jobs[accountId] = job;
      job.done = _run(accountId, job);
    }
    return status(accountId);
  }

  /// The ready file of [accountId], or null.
  ExportFile? find(UuidValue accountId) {
    final ready = _jobs[accountId]?.ready;
    if (ready == null) return null;
    if (clock().isBefore(ready.expiresAt)) return ready;
    _drop(accountId);
    return null;
  }

  /// Stops the export of [accountId] and deletes its file, then runs
  /// [delete]. No export of the account starts until [delete] ends
  /// (GH105-AC12).
  Future<T> whileBlocked<T>(
    UuidValue accountId,
    Future<T> Function() delete,
  ) async {
    _blocked.add(accountId);
    try {
      final job = _jobs[accountId];
      job?.stopped = true;
      await job?.done;
      _drop(accountId);
      return await delete();
    } finally {
      _blocked.remove(accountId);
    }
  }

  Future<void> _run(UuidValue accountId, _Job job) async {
    try {
      final session = await _createSession();
      try {
        final name = await writeAccountExport(
          session,
          accountId: accountId,
          file: job.file,
          at: clock().toUtc(),
          onPage: (links) async {
            job.links = links;
            await afterPage?.call();
            if (job.stopped) throw const ExportStopped();
          },
        );
        if (job.stopped) throw const ExportStopped();
        job.ready = (
          file: job.file,
          name: '$name.zip',
          bytes: await job.file.length(),
          expiresAt: clock().toUtc().add(exportLifetime),
        );
        job.expiry = Timer(exportLifetime, () {
          if (identical(_jobs[accountId], job)) _drop(accountId);
        });
      } finally {
        await session.close();
      }
    } on Object catch (error) {
      job.failed = true;
      _deleteFile(job);
      // The type only: a message can hold data of the person.
      if (error is! ExportStopped) {
        _warn('WARNING An export failed: ${error.runtimeType}');
      }
    }
  }

  void _drop(UuidValue accountId) {
    final job = _jobs.remove(accountId);
    if (job == null) return;
    job.expiry?.cancel();
    _deleteFile(job);
  }

  void _deleteFile(_Job job) {
    try {
      if (job.file.existsSync()) job.file.deleteSync();
    } on FileSystemException {
      _warn('WARNING Could not delete an export file.');
    }
  }
}

final class _Job {
  _Job(this.file);

  final File file;
  late final Future<void> done;
  int links = 0;
  bool stopped = false;
  bool failed = false;
  ExportFile? ready;
  Timer? expiry;

  bool get running => !failed && ready == null;
}
