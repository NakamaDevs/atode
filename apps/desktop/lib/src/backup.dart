import 'dart:async';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show BackupReportData;

import 'sync_scheduler.dart' show StartTimer;
import 'version.dart';

/// The iCloud Drive folder of the person on this Mac, as Finder shows it.
const icloudDriveFolder = 'Library/Mobile Documents/com~apple~CloudDocs';

/// The folder of the backups in iCloud Drive.
const backupFolderName = 'Atode Backups';

/// Names another iCloud Drive folder, for a test profile.
const icloudDriveVariable = 'ATODE_DESKTOP_ICLOUD_DRIVE';

/// The backup place in iCloud Drive (GH71-AC7), or null when iCloud Drive
/// is off on this Mac. The app has no sandbox, so it writes in the iCloud
/// Drive folder as in any folder, and the system uploads the files.
Directory? icloudBackupPlace({
  required String home,
  required Map<String, String> environment,
}) {
  final drive = Directory(
    environment[icloudDriveVariable] ?? '$home/$icloudDriveFolder',
  );
  if (!drive.existsSync()) return null;
  return Directory('${drive.path}/$backupFolderName');
}

/// The backup place in a folder that the person chose (GH71-AC16):
/// `Atode Backups` in [folder], or [folder] itself when it has that name
/// (GH71-AC17).
Directory chosenBackupPlace(String folder) {
  final trimmed = folder.length > 1 && folder.endsWith('/')
      ? folder.substring(0, folder.length - 1)
      : folder;
  return trimmed.split('/').last == backupFolderName
      ? Directory(trimmed)
      : Directory('$trimmed/$backupFolderName');
}

/// How often a scheduled backup runs.
enum BackupInterval {
  day(Duration(days: 1), 'Every day'),
  week(Duration(days: 7), 'Every week');

  const BackupInterval(this.duration, this.label);

  final Duration duration;
  final String label;
}

/// The backup settings and the result of the last backup, kept in the
/// profile.
final class BackupStatus {
  var enabled = false;
  var interval = BackupInterval.day;

  /// When the last backup ran, good or not.
  DateTime? lastAt;

  /// When the last good backup ran.
  DateTime? lastGoodAt;

  /// The folder name of the last good backup.
  String? lastName;

  /// Why the last backup failed, or null after a good one.
  String? lastError;

  /// The folder that the person chose for the backups (GH-71 step 1b), or
  /// null for iCloud Drive.
  String? folder;

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'interval': interval.name,
    'lastAt': lastAt?.toIso8601String(),
    'lastGoodAt': lastGoodAt?.toIso8601String(),
    'lastName': lastName,
    'lastError': lastError,
    'folder': folder,
  };

  static BackupStatus fromJson(Object? json) {
    final status = BackupStatus();
    if (json is! Map) return status;
    DateTime? time(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toUtc() : null;
    status
      ..enabled = json['enabled'] == true
      ..interval =
          BackupInterval.values.asNameMap()[json['interval']] ??
          BackupInterval.day
      ..lastAt = time(json['lastAt'])
      ..lastGoodAt = time(json['lastGoodAt'])
      ..lastName = json['lastName'] is String
          ? json['lastName'] as String
          : null
      ..lastError = json['lastError'] is String
          ? json['lastError'] as String
          : null
      ..folder =
          json['folder'] is String && (json['folder'] as String).isNotEmpty
          ? json['folder'] as String
          : null;
    return status;
  }
}

/// The scheduled backup of the desktop app (GH71-AC7, GH71-AC8).
///
/// While the app runs, it checks at [start] and then each [check] whether
/// a backup is due. A backup first tries a sync, then writes each stored
/// link record as it is to a new folder in [place].
final class DesktopBackup {
  DesktopBackup({
    required this.area,
    Directory? place,
    Directory? Function()? findPlace,
    required this.device,
    required this.sync,
    this.report,
    this.articles,
    this.home,
    DateTime Function()? clock,
    StartTimer? startTimer,
    this.check = const Duration(hours: 1),
    this.keep = 7,
  }) : _findPlace = findPlace ?? (() => place),
       _clock = clock ?? DateTime.now,
       _startTimer = startTimer ?? Timer.new;

  /// The key of the status in the profile.
  static const storageKey = 'atode.desktop.backup.v1';

  final KeyedStorageArea area;

  /// The backup folder, or null when iCloud Drive is off.
  final Directory? Function() _findPlace;

  /// The backup folder: the one in the folder that the person chose, else
  /// the one in iCloud Drive, or null when iCloud Drive is off.
  /// [findPlace] looks for iCloud Drive before each backup, so iCloud
  /// Drive that comes on while the app runs is found. A fixed `place` is
  /// for a test.
  Directory? get place => switch (status.folder) {
    final folder? => chosenBackupPlace(folder),
    null => _findPlace(),
  };
  final String device;
  final Future<void> Function() sync;

  /// The articles for the backup (GH-41 step 3): `backupArticles` of the
  /// service. Null, or a call that fails, gives a backup with no
  /// articles.
  final Future<List<BackupArticle>> Function()? articles;

  /// Sends the report of each backup to the server (GH71-AC15), or null.
  /// Its error never changes the result of the backup.
  final Future<void> Function(BackupReportData report)? report;

  /// The home folder. A reason in a report has it as `~`.
  final String? home;
  final Duration check;
  final int keep;
  final DateTime Function() _clock;
  final StartTimer _startTimer;

  var status = BackupStatus();

  /// Whether a backup runs now.
  var running = false;

  /// Called after each change of [status] or [running].
  void Function()? onChange;

  Timer? _timer;
  Future<void> _last = Future.value();

  /// Completes when the last backup that the schedule started ends.
  Future<void> get idle => _last;

  Future<void> load() async {
    status = BackupStatus.fromJson(await area.get(storageKey));
    onChange?.call();
  }

  Future<void> setEnabled(bool on) => _store(() => status.enabled = on);

  Future<void> setInterval(BackupInterval interval) =>
      _store(() => status.interval = interval);

  /// Sets the folder that the person chose, or null for iCloud Drive
  /// (GH71-AC16, GH71-AC19). The backups in the old place stay.
  Future<void> setFolder(String? folder) => _store(
    () => status.folder = folder == null || folder.isEmpty ? null : folder,
  );

  /// Whether a scheduled backup is due at [now].
  bool due(DateTime now) {
    if (!status.enabled) return false;
    final last = status.lastGoodAt;
    if (last == null) return true;
    final age = now.difference(last);
    // A last backup in the future comes from a clock change. Without this,
    // no backup would run until the clock reaches it.
    return age.isNegative || age >= status.interval.duration;
  }

  /// Checks now, and each [check] from now on.
  void start() {
    if (_timer != null) return;
    _arm();
    _scheduled();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _arm() {
    _timer = _startTimer(check, () {
      _arm();
      _scheduled();
    });
  }

  void _scheduled() {
    final run = runIfDue();
    _last = run.then<void>((_) {}, onError: (Object _) {});
  }

  /// Makes a backup when one is due. Returns null when none is due.
  Future<BackupResult?> runIfDue() async => due(_clock()) ? now() : null;

  /// Makes a backup now, as "Back up now" does.
  Future<BackupResult> now() async {
    if (running) return const BackupFailed('A backup runs already.');
    running = true;
    onChange?.call();
    final BackupResult result;
    final DateTime at;
    try {
      result = await _backup();
      at = _clock().toUtc();
      status.lastAt = at;
      switch (result) {
        case BackupWritten(:final name):
          status
            ..lastGoodAt = at
            ..lastName = name
            ..lastError = null;
        case BackupFailed(:final reason):
          status.lastError = reason;
      }
      await area.set(storageKey, status.toJson());
    } finally {
      running = false;
      onChange?.call();
    }
    // After the backup ends, so a slow server does not keep "Backing up"
    // on the screen.
    await _report(result, at);
    return result;
  }

  Future<void> _report(BackupResult result, DateTime at) async {
    final send = report;
    if (send == null) return;
    final data = switch (result) {
      BackupWritten(:final name, :final linkCount, :final linksSha256) =>
        BackupReportData(
          device: _reportDevice,
          at: at,
          ok: true,
          linkCount: linkCount,
          appVersion: desktopVersion,
          formatVersion: backupFormatVersion,
          name: name,
          linksSha256: linksSha256,
        ),
      BackupFailed(:final reason) => BackupReportData(
        device: _reportDevice,
        at: at,
        ok: false,
        linkCount: 0,
        error: _short(_withoutHome(reason)),
        appVersion: desktopVersion,
        formatVersion: backupFormatVersion,
      ),
    };
    try {
      await send(data);
    } on Object {
      // The backup is in its place. The next backup reports again.
    }
  }

  /// The device part of the folder name. The server takes at most 64
  /// lowercase letters, digits, and hyphens.
  String get _reportDevice {
    final slug = deviceSlug(device);
    return slug.length <= 64
        ? slug
        : slug.substring(0, 64).replaceAll(RegExp(r'-+$'), '');
  }

  String _withoutHome(String text) {
    final home = this.home;
    return home == null || home.isEmpty ? text : text.replaceAll(home, '~');
  }

  /// The server takes a reason of at most 500 characters.
  static String _short(String text) =>
      text.length <= 500 ? text : '${text.substring(0, 499)}…';

  Future<BackupResult> _backup() async {
    final place = this.place;
    // Atode never makes the chosen folder: it can be a disk that is not
    // connected, or a drive that is not mounted (GH71-AC18).
    if (status.folder case final folder? when !Directory(folder).existsSync()) {
      return BackupFailed(
        'The backup folder ${_withoutHome(folder)} is not there.',
      );
    }
    // iCloud Drive can go off while the app runs.
    if (place == null || !place.parent.existsSync()) {
      return const BackupFailed('iCloud Drive is off on this Mac.');
    }
    try {
      await sync();
    } on Object {
      // The backup has the copy of this Mac, synced or not.
    }
    final Map<String, Object?> stored;
    try {
      stored = await storedLinkRecords(area);
    } on FormatException {
      return const BackupFailed(
        'The stored links are not a JSON object. Nothing was written.',
      );
    } on Object catch (error) {
      return BackupFailed('The links could not be read: $error');
    }
    try {
      await place.create();
    } on FileSystemException catch (error) {
      return BackupFailed('${place.path} could not be made: ${error.message}');
    }
    var texts = const <BackupArticle>[];
    try {
      texts = await articles?.call() ?? const [];
    } on Object {
      // The links are the backup; the articles are an addition.
    }
    final content = buildBackup(
      records: stored,
      createdAt: _clock(),
      device: device,
      appVersion: desktopVersion,
      articles: texts,
    );
    return BackupFolder(place, keep: keep).write(content);
  }

  Future<void> _store(void Function() change) async {
    change();
    await area.set(storageKey, status.toJson());
    onChange?.call();
  }
}
