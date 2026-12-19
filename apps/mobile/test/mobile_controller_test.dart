import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('V2-AC7 a shared URL is saved once, with the status "Saved"', () async {
    final area = memoryArea();
    final controller = controllerFor(area);
    await controller.load();
    await controller.receive(
      SharedItem(text: 'https://Example.com/a#top', subject: 'Synthetic A'),
    );
    expect(controller.status, 'Saved');
    expect(controller.live.loaded.map((l) => l.normalizedUrl), [
      'https://example.com/a',
    ]);
    expect(controller.live.loaded.single.title, 'Synthetic A');
  });

  test(
    'V2-AC7 the same URL again says "Already saved" and adds nothing',
    () async {
      final controller = controllerFor(memoryArea());
      await controller.receive(SharedItem(text: 'https://example.com/a'));
      await controller.receive(SharedItem(text: 'https://example.com/a'));
      expect(controller.status, 'Already saved');
      expect(controller.live.loaded, hasLength(1));
    },
  );

  test('V2-AC7 a text with no URL saves nothing: "No link to save"', () async {
    final controller = controllerFor(memoryArea());
    await controller.receive(SharedItem(text: 'just words'));
    expect(controller.status, 'No link to save');
    expect(controller.live.loaded, isEmpty);
  });

  test('V2-AC8 GH18-AC4 with no token, a new link is marked to push', () async {
    final area = memoryArea();
    final controller = controllerFor(area);
    await controller.receive(SharedItem(text: 'https://example.com/push'));
    final state = await SyncStateStore(area).read();
    expect(state.pending, ['https://example.com/push']);
    expect(controller.live.loaded.single.source.name, 'manual');
  });

  test(
    'V2-AC6 a new controller on the same area lists the saved links',
    () async {
      final area = memoryArea();
      await controllerFor(area)
          .receive(SharedItem(text: 'https://example.com/1'));
      final again = controllerFor(area);
      await again.load();
      expect(again.live.loaded.map((l) => l.url), ['https://example.com/1']);
      expect(again.status, isNull);
    },
  );

  test('a store that fails gives "The link was not saved."', () async {
    final controller = controllerFor(_BrokenArea());
    final handled = await controller.receive(
      SharedItem(text: 'https://example.com/x'),
    );
    expect(controller.status, 'The link was not saved.');
    expect(handled, isFalse, reason: 'GH19-AC6 keeps the inbox file');
  });

  test('GH19-AC6 every other result is handled', () async {
    final controller = controllerFor(memoryArea());
    expect(await controller.receive(SharedItem(text: 'no link')), isTrue);
    final url = SharedItem(url: 'https://example.com/ios');
    expect(await controller.receive(url), isTrue);
    expect(controller.status, 'Saved');
    expect(await controller.receive(url), isTrue);
    expect(controller.status, 'Already saved');
  });
}

final class _BrokenArea implements KeyedStorageArea {
  @override
  Future<Object?> get(String key) async => null;

  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) async => {};

  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) async => {};

  @override
  Future<void> setMany(Map<String, Object?> items) =>
      Future.error(StateError('disk full'));

  @override
  Future<void> removeMany(Iterable<String> keys) async {}

  @override
  Future<void> remove(String key) async {}

  @override
  Future<void> set(String key, Object? value) =>
      Future.error(StateError('disk full'));
}
