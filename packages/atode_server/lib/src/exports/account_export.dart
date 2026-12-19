import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup.dart';
import 'package:serverpod/serverpod.dart';

import '../links/postgres_link_store.dart';
import 'zip_file_writer.dart';

/// The device part of the folder name of an export.
const exportDevice = 'server';

/// The links of one page, and the articles of one page. An article has at
/// most 1 MiB, so a page of articles has a known limit.
const exportLinkPage = 500;
const exportArticlePage = 50;

/// The account of an export is gone, or its deletion began.
final class ExportStopped implements Exception {
  const ExportStopped();
}

const _pretty = JsonEncoder.withIndent('  ');

/// Writes all data of [accountId] to [file] as one zip, and returns the
/// name of the backup folder in it (GH106-AC3).
///
/// It reads one `REPEATABLE READ` snapshot (GH106-AC4), in pages.
/// [onPage] runs after each page with the links until now. It throws
/// [ExportStopped] to stop the job.
Future<String> writeAccountExport(
  Session session, {
  required UuidValue accountId,
  required File file,
  required DateTime at,
  required Future<void> Function(int links) onPage,
}) async {
  final folder = backupName(at, exportDevice);
  final zip = await ZipFileWriter.create(file);
  try {
    await session.db.transaction(
      (transaction) async {
        var links = 0;

        Future<List<List<Object?>>> query(
          String sql, [
          Map<String, Object> more = const {},
        ]) => session.db.unsafeQuery(
          sql,
          parameters: QueryParameters.named({
            'account': accountId.uuid,
            ...more,
          }),
          transaction: transaction,
        );

        /// A JSON list of the links, as bytes.
        Stream<List<int>> records({required bool deleted}) async* {
          var after = '';
          var first = true;
          yield utf8.encode('[');
          while (true) {
            final page = await PostgresLinkStore.exportPage(
              session,
              accountId: accountId,
              after: after,
              limit: exportLinkPage,
              deleted: deleted,
              transaction: transaction,
            );
            if (page.isEmpty) break;
            final text = StringBuffer();
            for (final stored in page) {
              text
                ..write(first ? '\n' : ',\n')
                ..write(
                  jsonEncode({
                    ...stored.toLink().toJson(),
                    if (deleted)
                      'deletedAt': stored.row.deletedAt!.toIso8601String(),
                  }),
                );
              first = false;
            }
            yield utf8.encode('$text');
            after = page.last.row.normalizedUrl;
            if (!deleted) links += page.length;
            await onPage(links);
          }
          yield utf8.encode('\n]\n');
        }

        final account = await _account(query);
        if (account == null) throw const ExportStopped();
        await onPage(0);
        Stream<List<int>> json(Object? value) =>
            Stream.value(utf8.encode('${_pretty.convert(value)}\n'));
        await zip.add('$folder/account.json', json(account));
        final digest = await zip.add(
          '$folder/$linksFile',
          records(deleted: false),
        );
        await zip.add('$folder/deleted-links.json', records(deleted: true));

        final articles = <ManifestArticle>[];
        var after = '';
        while (true) {
          final page = await query(
            'SELECT l."normalizedUrl", a."source", a."markdown" '
            'FROM link l JOIN article a ON a."linkId" = l."id" '
            'WHERE l."accountId" = @account::uuid AND l."deletedAt" IS NULL '
            'AND l."normalizedUrl" > @after '
            'ORDER BY l."normalizedUrl" LIMIT @limit',
            {'after': after, 'limit': exportArticlePage},
          );
          for (final row in page) {
            final key = row[0]! as String;
            articles.add((
              normalizedUrl: key,
              source: row[1]! as String,
              digest: await zip.add(
                '$folder/${articlePath(articleName(key))}',
                Stream.value(utf8.encode(row[2]! as String)),
              ),
            ));
          }
          await onPage(links);
          if (page.length < exportArticlePage) break;
          after = page.last[0]! as String;
        }

        await zip.add(
          '$folder/$manifestFile',
          Stream.value(
            buildManifest(
              createdAt: at,
              device: exportDevice,
              appVersion: 'server',
              linkCount: links,
              links: digest,
              articles: articles,
            ),
          ),
        );
      },
      settings: const TransactionSettings(
        isolationLevel: IsolationLevel.repeatableRead,
      ),
    );
    await zip.finish();
    return folder;
  } on Object {
    await zip.abort();
    rethrow;
  }
}

/// The content of `account.json`, or null when the account is gone. Each
/// column is named here, so a new secret column is never in an export by
/// accident (GH106-AC5).
Future<Map<String, Object?>?> _account(
  Future<List<List<Object?>>> Function(String sql) query,
) async {
  Future<List<Map<String, Object?>>> list(
    String table,
    List<String> columns, {
    String where = '"accountId" = @account::uuid',
    String order = '"createdAt"',
  }) async => [
    for (final row in await query(
      'SELECT ${columns.map((c) => '"$c"').join(', ')} FROM $table '
      'WHERE $where ORDER BY $order',
    ))
      {for (final (i, column) in columns.indexed) column: _plain(row[i])},
  ];

  final account = await list('account', [
    'displayName',
    'githubLogin',
    'githubUserId',
    'email',
    'emailVerifiedAt',
    'createdAt',
    'maxLinks',
  ], where: 'id = @account::uuid');
  if (account.isEmpty) return null;
  return {
    'account': account.single,
    'emailsThatWaitForACheck': await list('email_verification', [
      'email',
      'createdAt',
      'expiresAt',
    ]),
    'devices': await list('client', [
      'label',
      'kind',
      'method',
      'createdAt',
      'revokedAt',
    ]),
    'passkeys': await list('passkey', [
      'label',
      'createdAt',
      'lastUsedAt',
      'backupState',
    ]),
    'webSessions': await list('web_session', ['createdAt', 'lastUsedAt']),
    'backupReports': await list('backup_report', [
      'device',
      'at',
      'ok',
      'linkCount',
      'error',
      'appVersion',
      'name',
      'receivedAt',
    ], order: '"receivedAt"'),
    'invitesYouMade': await list('invite', [
      'note',
      'createdAt',
      'expiresAt',
      'usedAt',
      'canceledAt',
    ], where: '"createdBy" = @account::uuid'),
  };
}

Object? _plain(Object? value) =>
    value is DateTime ? value.toUtc().toIso8601String() : value;
