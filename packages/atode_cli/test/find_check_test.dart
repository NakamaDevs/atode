import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show LinkQuery;
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

import '../tool/find_check.dart';

const _account = '00000000-0000-4000-8000-000000006101';
const _client = '00000000-0000-4000-8000-000000006102';

void main() {
  group('GH97-AC22 seed SQL', () {
    final sql = seedSql(_account, _client);

    test('each statement names the test account', () {
      final statements = sql
          .split(';')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty);
      expect(statements, isNotEmpty);
      for (final statement in statements) {
        expect(statement, contains(_account), reason: statement);
      }
    });

    test('each link has the test client and a find-check.example URL', () {
      final urls = RegExp(r"'(https?://[^']*)'").allMatches(sql);
      expect(urls, isNotEmpty);
      for (final url in urls) {
        expect(url.group(1), startsWith('https://find-check.example/'));
      }
      expect(sql, contains(_client));
    });

    test('refuses an id that is not a UUID', () {
      expect(
        () => seedSql("x'; DROP TABLE link; --", _client),
        throwsArgumentError,
      );
    });
  });

  group('GH97-AC23 checks', () {
    test('passes when each count is right', () async {
      final lines = <String>[];
      final failed = await runChecks(_rightFind, lines.add);
      expect(failed, 0, reason: lines.join('\n'));
      expect(
        lines.where((l) => l.startsWith('PASS')),
        hasLength(checks.length + 1),
      );
    });

    test('fails on a wrong count, and prints counts only', () async {
      final lines = <String>[];
      final failed = await runChecks((query, limit, cursor) async {
        final page = await _rightFind(query, limit, cursor);
        return query.archived == true
            ? LinkFindPage(links: [...page.links, ...page.links], cursor: null)
            : page;
      }, lines.add);
      expect(failed, 1);
      expect(
        lines.singleWhere((l) => l.startsWith('FAIL')),
        contains('archived: 2 links, expected 1'),
      );
      for (final line in lines) {
        expect(line, isNot(contains('find-check.example')));
        expect(line, isNot(contains('Findcheck ')));
      }
    });

    test('fails when a call fails, with the error type only', () async {
      final lines = <String>[];
      final failed = await runChecks(
        (query, limit, cursor) => throw StateError('secret value'),
        lines.add,
      );
      expect(failed, checks.length + 1);
      expect(lines.join('\n'), isNot(contains('secret value')));
      expect(lines.first, contains('StateError'));
    });
  });
}

/// A fake `link.find` over the seeded links, with the expected counts of
/// [checks]: each check names its links, so the fake gives them.
Future<LinkFindPage> _rightFind(
  LinkQuery query,
  int limit,
  String? cursor,
) async {
  final check = checks.firstWhere(
    (c) => c.query.toJson().toString() == query.toJson().toString(),
    orElse: () => pagingCheck,
  );
  final all = [
    for (var i = 0; i < check.count; i++)
      Link.capture(
        url: 'https://find-check.example/$i',
        title: 'Findcheck $i',
        savedAt: DateTime.utc(2026, 1, 1, 0, check.count - i),
        source: LinkSource.manual,
      ),
  ];
  final start = cursor == null ? 0 : int.parse(cursor);
  final end = (start + limit).clamp(0, all.length);
  return LinkFindPage(
    links: all.sublist(start, end),
    cursor: end < all.length ? '$end' : null,
  );
}
