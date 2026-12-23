// The session calls of AtodeService, which the desktop app uses (GH-126).
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

import 'sync/fake_storage_area.dart';

final class _NoVault implements TokenVault {
  @override
  String get description => 'no vault';

  @override
  Future<String?> read(String profile) async => null;

  @override
  Future<void> write(String profile, String token) async {}

  @override
  Future<bool> delete(String profile) async => false;
}

final now = DateTime.utc(2026, 12, 22, 12);

Link link(int i, List<String> tags) => Link.capture(
  url: 'https://example.com/$i',
  title: 'Link $i',
  savedAt: DateTime.utc(2026, 12, 20, 0, 0, i),
  source: LinkSource.chromeExtension,
).copyWith(tags: tags);

void main() {
  late FakeStorageArea area;
  late AtodeService service;

  Future<List<String>> tagsOf(int i) async =>
      (await service.store.find(link(i, const []).normalizedUrl))!.tags;
  Future<SyncState> state() => SyncStateStore(area).read();

  setUp(() async {
    area = FakeStorageArea();
    service = AtodeService(
      profile: 'test',
      area: area,
      vault: _NoVault(),
      clock: () => now,
    );
    await service.store.writeAll(
      put: [
        link(1, ['a', 'session:Old', 'b']),
        link(2, ['session:Old']).archive(DateTime.utc(2026, 12, 21)),
        link(3, ['session:Other']),
        link(4, ['a']),
      ],
    );
    area.writes = 0;
  });

  test('GH126-AC1: sessions reads the local copy', () async {
    expect(
      [for (final s in await service.sessions()) (s.name, s.links)],
      [('Other', 1), ('Old', 2)],
    );
    final links = await service.sessionLinks('session:Old');
    expect(
      [for (final l in await links.read(0, 9)) l!.title],
      ['Link 2', 'Link 1'],
    );
  });

  test('GH126-AC2: a rename changes each link, and queues only the tags '
      'with one write', () async {
    expect(await service.renameSession('session:Old', ' New '), 2);
    expect(await tagsOf(1), ['a', 'session:New', 'b']);
    expect(await tagsOf(2), ['session:New']);
    expect(await tagsOf(3), ['session:Other']);
    expect((await state()).changes, {
      link(1, const []).normalizedUrl: PendingChange(tagsChangedAt: now),
      link(2, const []).normalizedUrl: PendingChange(tagsChangedAt: now),
    });
    expect(area.writes, 2, reason: 'one of the queue, one of the links');
  });

  test('GH126-AC2: a name that is not valid, or that another session has, '
      'changes nothing', () async {
    await expectLater(
      service.renameSession('session:Old', '  '),
      throwsFormatException,
    );
    await expectLater(
      service.renameSession('session:Old', 'Other'),
      throwsA(isA<SessionExistsException>()),
    );
    expect(await service.renameSession('session:Old', 'Old'), 0);
    expect(await tagsOf(1), ['a', 'session:Old', 'b']);
    expect((await state()).changes, isEmpty);
  });

  test('GH126-AC2: a removal keeps the links and the other tags', () async {
    expect(await service.removeSession('session:Old'), 2);
    expect(await tagsOf(1), ['a', 'b']);
    expect(await tagsOf(2), isEmpty);
    expect([for (final s in await service.sessions()) s.name], ['Other']);
  });

  test('GH126-AC2: archive all archives the live links only', () async {
    expect(await service.archiveSession('session:Old'), 1);
    final first = await service.store.find(link(1, const []).normalizedUrl);
    final second = await service.store.find(link(2, const []).normalizedUrl);
    expect(first!.archivedAt, now);
    expect(second!.archivedAt, DateTime.utc(2026, 12, 21));
    expect((await state()).changes, {
      first.normalizedUrl: PendingChange(archivedChangedAt: now),
    });
  });

  test('GH126-AC2: a change of many links joins an earlier change of the '
      'queue', () async {
    await service.markRead('https://example.com/1');
    await service.renameSession('session:Old', 'New');
    expect(
      (await state()).changes[link(1, const []).normalizedUrl],
      PendingChange(readChangedAt: now, tagsChangedAt: now),
    );
  });
}
