@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// GH71-AC11 to AC13: devices report backups, and the web session reads
/// the last report of each client of its account.
void main() {
  late Serverpod pod;
  late String origin;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    origin = publicOrigin(pod).toString();
  });

  tearDownAll(() async {
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() => resetAccounts(pod));

  Future<T> db<T>(Future<T> Function(Session session) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  Future<String> signIn(int githubUserId) => db((session) async {
    final account = await Accounts(session).findOrCreate(
      githubUserId: githubUserId,
      githubLogin: 'user$githubUserId',
    );
    return WebSessions(session).create(account.id!);
  });

  Future<Client> browser(String session) async {
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..session = session
      ..origin = origin;
    final client = proxy.client();
    addTearDown(() async {
      client.close();
      await proxy.close();
    });
    return client;
  }

  Client tokenClient(String token) {
    final client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(client.close);
    return client;
  }

  final sha = 'ab' * 32;

  BackupReportData good({DateTime? at, int linkCount = 25}) => BackupReportData(
    device: 'desktop-macos',
    at: at ?? DateTime.utc(2026, 12, 14, 21),
    ok: true,
    linkCount: linkCount,
    appVersion: '0.5.0',
    formatVersion: 1,
    name: 'atode-backup-20261214T210000Z-desktop-macos',
    linksSha256: sha,
  );

  BackupReportData failed({DateTime? at}) => BackupReportData(
    device: 'desktop-macos',
    at: at ?? DateTime.utc(2026, 12, 14, 22),
    ok: false,
    linkCount: 0,
    error: 'iCloud Drive is off on this Mac.',
    appVersion: '0.5.0',
    formatVersion: 1,
  );

  /// A signed-in web session and one device client of its account.
  Future<({Client web, Client device, NewClientToken created})> setUpAccount(
    int githubUserId,
    String label,
  ) async {
    final web = await browser(await signIn(githubUserId));
    final created = await web.account.createClient(label);
    return (web: web, device: tokenClient(created.token), created: created);
  }

  group('GH71-AC11 a device reports a backup', () {
    test('the report is the last report of the client', () async {
      final account = await setUpAccount(71, 'Desktop on macOS');
      await account.device.backup.report(good());
      final reports = await account.web.account.listBackupReports();
      expect(reports, hasLength(1));
      final report = reports.single;
      expect(report.clientId, account.created.client.id);
      expect(report.clientLabel, 'Desktop on macOS');
      expect(report.device, 'desktop-macos');
      expect(report.at, DateTime.utc(2026, 12, 14, 21));
      expect(report.ok, isTrue);
      expect(report.linkCount, 25);
      expect(report.error, isNull);
      expect(report.appVersion, '0.5.0');
      expect(report.name, 'atode-backup-20261214T210000Z-desktop-macos');
    });

    test(
      'a newer report replaces it, and an older one changes nothing',
      () async {
        final account = await setUpAccount(71, 'Desktop on macOS');
        await account.device.backup.report(good());
        await account.device.backup.report(failed());
        var report = (await account.web.account.listBackupReports()).single;
        expect(report.ok, isFalse);
        expect(report.error, 'iCloud Drive is off on this Mac.');
        await account.device.backup.report(
          good(at: DateTime.utc(2026, 12, 14, 20)),
        );
        report = (await account.web.account.listBackupReports()).single;
        expect(report.ok, isFalse, reason: 'the older report is ignored');
        final rows = await db(
          (session) =>
              session.db.unsafeQuery('SELECT count(*) FROM backup_report'),
        );
        expect(rows.single.single, 1);
      },
    );

    test('a report needs a device token', () async {
      final client = Client(serverUri(pod).toString());
      addTearDown(client.close);
      await expectLater(
        client.backup.report(good()),
        throwsA(
          isA<ServerpodClientHttpException>().having(
            (e) => e.statusCode,
            'statusCode',
            HttpStatus.unauthorized,
          ),
        ),
      );
    });
  });

  group('GH71-AC12 the server refuses a report that is not valid', () {
    final refused = throwsA(isA<InvalidBackupReport>());

    test('each wrong field is refused and nothing is kept', () async {
      final account = await setUpAccount(72, 'Desktop on macOS');
      final base = good();
      final wrong = <String, BackupReportData>{
        'negative count': base.copyWith(linkCount: -1),
        'long device': base.copyWith(device: 'd' * 65),
        'device with a space': base.copyWith(device: 'desktop macos'),
        'empty app version': base.copyWith(appVersion: ''),
        'long app version': base.copyWith(appVersion: '1' * 33),
        'long name': base.copyWith(name: 'n' * 129),
        'short sha': base.copyWith(linksSha256: 'ab' * 31),
        'sha with capitals': base.copyWith(linksSha256: 'AB' * 32),
        'good with no name': base.copyWith(name: null),
        'good with an error': base.copyWith(error: 'x'),
        'format 0': base.copyWith(formatVersion: 0),
        'in the future': base.copyWith(
          at: DateTime.now().toUtc().add(const Duration(minutes: 6)),
        ),
        'failed with no reason': failed().copyWith(error: null),
        'long reason': failed().copyWith(error: 'e' * 501),
      };
      for (final MapEntry(:key, :value) in wrong.entries) {
        await expectLater(
          account.device.backup.report(value),
          refused,
          reason: key,
        );
      }
      expect(await account.web.account.listBackupReports(), isEmpty);
    });

    test('a time 4 minutes ahead is taken', () async {
      final account = await setUpAccount(72, 'Desktop on macOS');
      await account.device.backup.report(
        good(at: DateTime.now().toUtc().add(const Duration(minutes: 4))),
      );
      expect(await account.web.account.listBackupReports(), hasLength(1));
    });
  });

  group('GH71-AC13 the account sees only its own reports', () {
    test('two accounts, a revoked client, and the client order', () async {
      final first = await setUpAccount(73, 'Desktop on macOS');
      final phone = await first.web.account.createClient('iPhone');
      final old = await first.web.account.createClient('Old Mac');
      await first.device.backup.report(good());
      await tokenClient(phone.token).backup.report(failed());
      await tokenClient(old.token).backup.report(good());
      await first.web.account.revokeClient(old.client.id);

      final second = await setUpAccount(74, 'Other desktop');
      await second.device.backup.report(good(linkCount: 3));

      final reports = await first.web.account.listBackupReports();
      expect(
        [for (final r in reports) r.clientLabel],
        ['Desktop on macOS', 'iPhone'],
      );
      expect(reports.last.ok, isFalse);
      final other = await second.web.account.listBackupReports();
      expect([for (final r in other) r.linkCount], [3]);
    });

    test('no web session gets 401', () async {
      final client = await browser('not-a-session');
      await expectLater(
        client.account.listBackupReports(),
        throwsA(
          isA<ServerpodClientHttpException>().having(
            (e) => e.statusCode,
            'statusCode',
            HttpStatus.unauthorized,
          ),
        ),
      );
    });
  });
}
