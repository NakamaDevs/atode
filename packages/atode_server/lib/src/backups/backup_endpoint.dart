import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';

/// Takes the backup reports of devices (GH71-AC11, AC12). Every call needs
/// a device token, like the link endpoint. A report never holds link data.
class BackupEndpoint extends Endpoint {
  @override
  bool get requireLogin => true;

  /// How far the clock of a device can be ahead of the server.
  static const clockSlack = Duration(minutes: 5);

  static final _device = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
  static final _name = RegExp(r'^atode-backup-\d{8}T\d{6}Z-[a-z0-9-]+$');
  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');

  /// Keeps [report] as the last report of the client of the token. A
  /// report that is not newer than the kept one changes nothing.
  ///
  /// Throws [InvalidBackupReport], and keeps nothing, when a field is not
  /// valid.
  Future<void> report(Session session, BackupReportData report) async {
    final problem = check(report, DateTime.now().toUtc());
    if (problem != null) throw InvalidBackupReport(message: problem);
    final info = session.authenticated!;
    await session.db.transaction((transaction) async {
      // The account row first, as the deletion of an account locks it: the
      // two then wait for each other in one order (GH105-AC11).
      final account = await session.db.unsafeQuery(
        'SELECT 1 FROM account WHERE id = @account::uuid FOR KEY SHARE',
        parameters: QueryParameters.named({'account': info.userIdentifier}),
        transaction: transaction,
      );
      if (account.isEmpty) {
        throw NotAuthorizedException(
          reason: AuthenticationFailureReason.unauthenticated,
        );
      }
      // One statement, so two reports at the same time cannot make two rows.
      await session.db.unsafeExecute(
        'INSERT INTO backup_report ("id", "clientId", "accountId", "device", '
        '"at", "ok", "linkCount", "error", "appVersion", "formatVersion", '
        '"name", "linksSha256", "receivedAt") VALUES (gen_random_uuid(), '
        '@client, @account, @device, @at, @ok, @linkCount, @error, '
        '@appVersion, @formatVersion, @name, @sha, now()) '
        'ON CONFLICT ("clientId") DO UPDATE SET "device" = EXCLUDED."device", '
        '"at" = EXCLUDED."at", "ok" = EXCLUDED."ok", '
        '"linkCount" = EXCLUDED."linkCount", "error" = EXCLUDED."error", '
        '"appVersion" = EXCLUDED."appVersion", '
        '"formatVersion" = EXCLUDED."formatVersion", "name" = EXCLUDED."name", '
        '"linksSha256" = EXCLUDED."linksSha256", '
        '"receivedAt" = EXCLUDED."receivedAt" '
        'WHERE backup_report."at" < EXCLUDED."at"',
        parameters: QueryParameters.named({
          'client': info.authId,
          'account': info.userIdentifier,
          'device': report.device,
          'at': report.at.toUtc(),
          'ok': report.ok,
          'linkCount': report.linkCount,
          'error': report.error,
          'appVersion': report.appVersion,
          'formatVersion': report.formatVersion,
          'name': report.name,
          'sha': report.linksSha256,
        }),
        transaction: transaction,
      );
    });
  }

  /// The reason that [report] is not valid at [now], or null.
  static String? check(BackupReportData report, DateTime now) {
    if (report.device.length > 64 || !_device.hasMatch(report.device)) {
      return 'device must be 1 to 64 lowercase letters, digits, and hyphens.';
    }
    if (report.at.toUtc().isAfter(now.add(clockSlack))) {
      return 'at is more than ${clockSlack.inMinutes} minutes in the future.';
    }
    if (report.linkCount < 0) return 'linkCount is negative.';
    if (report.appVersion.isEmpty || report.appVersion.length > 32) {
      return 'appVersion must have 1 to 32 characters.';
    }
    if (report.formatVersion < 1) return 'formatVersion must be 1 or more.';
    final name = report.name;
    if (name != null && (name.length > 128 || !_name.hasMatch(name))) {
      return 'name is not the name of a backup folder.';
    }
    final sha = report.linksSha256;
    if (sha != null && !_sha256.hasMatch(sha)) {
      return 'linksSha256 must be 64 lowercase hex digits.';
    }
    final error = report.error;
    if (report.ok) {
      if (error != null) return 'A good backup has no error.';
      if (name == null || sha == null) {
        return 'A good backup has a name and a linksSha256.';
      }
    } else if (error == null || error.trim().isEmpty || error.length > 500) {
      return 'A failed backup has an error of 1 to 500 characters.';
    }
    return null;
  }
}
