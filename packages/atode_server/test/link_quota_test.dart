@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_server/server.dart'
    show linkCountInterval, repeatLinkCounts;
import 'package:atode_server/src/links/link_quota.dart';
import 'package:serverpod/serverpod.dart' show UuidValue;
import 'package:test/test.dart';

void main() {
  group('GH40-AC1: ATODE_MAX_LINKS_PER_ACCOUNT', () {
    test('GH40-AC1: the default is 250000', () {
      expect(readMaxLinks(const {}), 250000);
      expect(readMaxLinks(const {maxLinksVariable: ''}), 250000);
      expect(readMaxLinks(const {maxLinksVariable: '  '}), 250000);
    });

    test('GH40-AC1: a positive whole number is the limit', () {
      expect(readMaxLinks(const {maxLinksVariable: '3'}), 3);
      expect(readMaxLinks(const {maxLinksVariable: ' 500000 '}), 500000);
    });

    for (final bad in ['0', '-1', '1.5', 'abc', '1e3']) {
      test('GH40-AC1: "$bad" stops the server and names the variable', () {
        expect(
          () => readMaxLinks({maxLinksVariable: bad}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(contains(maxLinksVariable), contains('"$bad"')),
            ),
          ),
        );
      });
    }
  });

  group('GH40-AC14: the repeated link count', () {
    late LinkQuota before;
    setUp(() => before = LinkQuota.current);
    tearDown(() => LinkQuota.current = before);

    test('GH40-AC14: the count runs once each interval, and stops when a '
        'later server sets a new limit', () async {
      final quota = LinkQuota(maxLinks: 5, log: (_) {});
      LinkQuota.current = quota;
      var counts = 0;
      final timer = repeatLinkCounts(
        () async => counts++,
        quota,
        interval: const Duration(milliseconds: 20),
      );
      addTearDown(timer.cancel);

      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(counts, greaterThanOrEqualTo(2));
      expect(timer.isActive, isTrue);

      LinkQuota.current = LinkQuota(maxLinks: 5, log: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final stopped = counts;
      expect(timer.isActive, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(counts, stopped);
    });

    test('GH40-AC14: the interval is 24 hours', () {
      expect(linkCountInterval, const Duration(hours: 24));
    });
  });

  group('GH40-AC15: the refusal line', () {
    final account = UuidValue.fromString(
      '00000000-0000-4000-8000-0000000000a1',
    );
    final other = UuidValue.fromString('00000000-0000-4000-8000-0000000000a2');
    final client = UuidValue.fromString('00000000-0000-4000-8000-0000000000c1');
    const refusal = LinkQuotaExceededException(
      limit: 5,
      liveLinks: 5,
      added: 1,
    );

    test('GH40-AC15: one line for each account in 10 minutes', () {
      var now = DateTime.utc(2026, 12, 9, 12);
      final lines = <String>[];
      final quota = LinkQuota(maxLinks: 5, log: lines.add, clock: () => now);

      quota.refused(refusal, account: account, client: client, method: 'save');
      expect(lines, hasLength(1));
      expect(jsonDecode(lines.single), {
        'event': 'link_quota_refused',
        'account': account.uuid,
        'client': client.uuid,
        'liveLinks': 5,
        'limit': 5,
        'method': 'save',
      });

      now = now.add(const Duration(minutes: 9, seconds: 59));
      quota.refused(refusal, account: account, client: client, method: 'save');
      expect(lines, hasLength(1), reason: 'the same account, inside 10 min');

      quota.refused(refusal, account: other, client: client, method: 'update');
      expect(lines, hasLength(2), reason: 'another account has its own line');

      now = now.add(const Duration(seconds: 1));
      quota.refused(refusal, account: account, client: client, method: 'save');
      expect(lines, hasLength(3), reason: '10 minutes after the first line');
    });

    test('GH40-AC13: the message names the limit, the count, and the net '
        'change', () {
      expect(
        const LinkQuotaExceededException(
          limit: 250000,
          liveLinks: 249999,
          added: 3,
        ).message,
        'The account holds at most 250000 links. It has 249999, and this '
        'call adds 3. Nothing was stored.',
      );
    });
  });
}
