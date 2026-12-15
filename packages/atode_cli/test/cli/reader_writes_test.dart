@TestOn('vm')
library;

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

import 'harness.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());

  test('GH73-AC15, AC18, AC21: the note and the tags of a link sync, and '
      'the goodlinks namespace does not change', () async {
    await h.signIn();
    final service = h.service('default');
    const url = 'https://example.com/gh73';
    await service.save(url, title: 'Synthetic GH-73');
    await service.sync();

    final noted = await service.putAtodeAttributes(url, {'note': 'Read'});
    expect(noted.customAttributes['atode'], {'note': 'Read'});
    final tagged = await service.setTags(url, [' work ', 'rust', 'work']);
    expect(tagged.tags, ['work', 'rust']);

    final outcome = await service.sync();
    expect(outcome!.status, SyncStatus.synced);
    expect(h.attributeCalls, [1]);
    final stored = h.server.states[normalizeUrl(url)]!.link;
    final atode = stored.customAttributes['atode']! as Map<String, Object?>;
    expect(atode['note'], 'Read');
    expect(atode['source'], 'atode');
    expect(stored.tags, ['work', 'rust']);
  });

  test('GH73-AC16: a note over the limit changes nothing', () async {
    final service = h.service('default');
    const url = 'https://example.com/gh73-big';
    await service.save(url);
    final before = await service.find(url);
    await expectLater(
      service.putAtodeAttributes(url, {'note': 'x' * 70000}),
      throwsArgumentError,
    );
    expect(await service.find(url), before);
  });
}
