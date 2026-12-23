/// GH-126 integration check (GH126-AC6): a rename of a session in an app
/// reaches a real local Atode server and another client.
///
/// It drives [AtodeService], the profile that the desktop app uses, with a
/// real sync over HTTP. It needs no browser, no Flutter, and no Keychain:
/// the token stays in memory. Every link is synthetic. It needs the local
/// Postgres and never runs against a deployed server:
///
///     mise run server:db:up
///     cd e2e && dart test scenarios/gh126_app_sessions_test.dart
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);

/// A vault in memory, so the check never touches the Keychain.
final class _MemoryVault implements TokenVault {
  final _tokens = <String, String>{};

  @override
  String get description => 'memory';

  @override
  Future<String?> read(String profile) async => _tokens[profile];

  @override
  Future<void> write(String profile, String token) async =>
      _tokens[profile] = token;

  @override
  Future<bool> delete(String profile) async => _tokens.remove(profile) != null;
}

void main() {
  if (server.deployed != null) {
    test(
      'GH126-AC6',
      () {},
      skip: 'It runs against a local server only, never a deployed one.',
    );
    return;
  }

  late Directory temp;

  /// A signed-in client with its own local copy.
  Future<AtodeService> client(String name) async {
    final vault = _MemoryVault();
    final folder = Directory(p.join(temp.path, name));
    final service = AtodeService(
      profile: name,
      area: openProfileArea(folder),
      vault: vault,
      folder: folder,
    );
    await vault.write(name, DeviceCredential(token: server.token).encode());
    await service.settings.setServerUrl(server.url);
    return service;
  }

  Future<void> sync(AtodeService service) async {
    final outcome = await service.sync();
    expect(outcome?.status, SyncStatus.synced, reason: '${outcome?.error}');
  }

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-sessions-e2e-');
    await server.setUp();
    await server.start();
  });

  tearDownAll(() async {
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH126-AC6: a rename in an app reaches the server and another '
      'client', () async {
    const base = 'https://atode-e2e.example/sessions';
    Link link(int i, List<String> tags) => Link.capture(
      url: '$base/$i',
      title: 'Synthetic session link $i',
      savedAt: DateTime.utc(2026, 12, 1, 0, i),
      source: LinkSource.chromeExtension,
    ).copyWith(tags: tags);
    // More links than one call of the sync takes.
    final links = [
      for (var i = 0; i < 120; i++) link(i, ['a', 'session:Old', 'b']),
      link(120, ['session:Other']),
    ];
    // The extension saves the session.
    final api = server.client();
    try {
      await ServerpodSyncBackend(api.link)
          .pushStates([for (final link in links) LinkState.created(link)]);
    } finally {
      api.close();
    }

    final app = await client('app');
    final other = await client('other');
    await sync(app);
    await sync(other);
    expect(
      [for (final s in await app.sessions()) (s.name, s.links)],
      [('Other', 1), ('Old', 120)],
    );

    expect(await app.renameSession('session:Old', 'New name'), 120);
    await sync(app);

    // The server, as the popup of the extension reads it.
    Future<List<Link>> find(String tag) async {
      final found = <Link>[];
      String? cursor;
      do {
        final page = await app.findLinks(
          LinkQuery(tags: [tag]),
          cursor: cursor,
        );
        found.addAll(page.links);
        cursor = page.cursor;
      } while (cursor != null);
      return found;
    }

    final renamed = await find('session:New name');
    expect(renamed, hasLength(120));
    for (final link in renamed) {
      expect(link.tags, ['a', 'session:New name', 'b'], reason: link.url);
    }
    expect(await find('session:Old'), isEmpty);
    expect(await find('session:Other'), hasLength(1));

    await sync(other);
    expect(
      [for (final s in await other.sessions()) (s.name, s.links)],
      [('Other', 1), ('New name', 120)],
    );
  });
}
