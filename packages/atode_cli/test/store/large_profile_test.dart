// The reads of a one-shot command on a real profile folder (GH-95).
@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 21, 12);

Link link(int i) {
  var link =
      Link.capture(
        url: 'https://example.com/$i',
        title: i % 7 == 0 ? 'Café $i' : 'Link $i',
        savedAt: noon.add(Duration(seconds: i ~/ 2)),
        source: LinkSource.goodLinks,
      ).copyWith(
        customAttributes: {
          'goodlinks': {'summary': 'hidden words'},
        },
      );
  if (i % 5 == 0) link = link.archive(noon);
  if (i % 2 == 0) link = link.markRead(noon);
  return link;
}

void main() {
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('atode-large-'));
  tearDown(() => home.deleteSync(recursive: true));

  /// A new service reads everything from the files, as a new process does.
  AtodeService open() => openProfileService(
    'default',
    environment: {'ATODE_HOME': home.path, 'ATODE_TOKEN': 'synthetic'},
  );

  test(
    'GH95-AC5: a list with a limit gives the links of a full read',
    () async {
      await open().store.writeAll(put: [for (var i = 0; i < 700; i++) link(i)]);
      for (final unread in [false, true]) {
        for (final all in [false, true]) {
          final full = await open().list(unread: unread, includeArchived: all);
          expect(full, isNotEmpty);
          for (final limit in [1, 50, AtodeService.everyLink]) {
            expect(
              await open().list(
                unread: unread,
                includeArchived: all,
                limit: limit,
              ),
              full.take(limit),
              reason: 'unread $unread, all $all, limit $limit',
            );
          }
        }
      }
    },
  );

  test(
    'GH95-AC2: a search with a limit gives the links of a full read',
    () async {
      await open().store.writeAll(put: [for (var i = 0; i < 700; i++) link(i)]);
      for (final query in ['CAFÉ', 'link 1', 'hidden', 'example.com/69', ' ']) {
        for (final all in [false, true]) {
          final full = await open().search(query, includeArchived: all);
          for (final limit in [3, AtodeService.everyLink]) {
            expect(
              await open().search(query, includeArchived: all, limit: limit),
              full.take(limit),
              reason: '"$query", all $all, limit $limit',
            );
          }
        }
      }
    },
  );

  test('GH95-AC4: a ref finds its link in the files', () async {
    final links = [for (var i = 0; i < 700; i++) link(i)];
    await open().store.writeAll(put: links);
    for (final link in links.take(12)) {
      expect(await open().find(linkRef(link)), link);
    }
    final archived = await open().archive(linkRef(links[1]));
    expect(await open().find(linkRef(links[1])), archived);
    await expectLater(
      open().find('ffffffffffff'),
      throwsA(isA<NoSuchLinkException>()),
    );
    // Four characters of 700 refs: two links share a start.
    final starts = <String, List<Link>>{};
    for (final link in links) {
      starts.putIfAbsent(linkRef(link).substring(0, 4), () => []).add(link);
    }
    final shared = starts.entries.firstWhere((entry) => entry.value.length > 1);
    await expectLater(
      open().find(shared.key),
      throwsA(
        isA<LinkNotUniqueException>().having(
          (error) => error.matches.map((link) => link.url).toSet(),
          'matches',
          shared.value.map((link) => link.url).toSet(),
        ),
      ),
    );
  });

  test('GH95-AC1: a command leaves a private index for the next one', () async {
    await open().store.writeAll(put: [for (var i = 0; i < 50; i++) link(i)]);
    await open().list(limit: 1);
    final index = File('${home.path}/default/links.index');
    expect(index.statSync().mode & 0x1ff, 0x180);
  });
}
