import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late FakeRemote remote;
  late FakeTabs tabs;
  late TabOptionsStore options;
  late List<bool> popups;
  late ToolbarActions actions;

  setUp(() {
    remote = FakeRemote();
    tabs = FakeTabs([
      tab(1, 'https://example.com/1', active: true),
      tab(2, 'https://example.com/2'),
    ]);
    popups = [];
    options = TabOptionsStore(FakeStorageArea());
    final store = FixedSettings(settings);
    final links = LinkService(
      settings: store,
      open: (_) => (links: remote, close: () {}),
      area: FakeStorageArea(),
    );
    actions = ToolbarActions(
      options: options,
      saver: TabSaver(links.save, SilentBadge()),
      sessions: SessionService(
        settings: store,
        open: (_) => (links: remote, close: () {}),
        tabs: tabs,
        badge: SilentBadge(),
        options: options,
      ),
      showPopup: (on) async => popups.add(on),
    );
  });

  test('GH109-AC17: the default click opens the popup, which saves the '
      'tab', () async {
    expect(await options.read(), (
      clickSavesAll: false,
      keepTabs: false,
      closePinned: false,
    ));
    await actions.start();
    expect(popups, [true]);
  });

  test('GH109-AC17: the option makes a click save all tabs', () async {
    await actions.setOptions((
      clickSavesAll: true,
      keepTabs: false,
      closePinned: false,
    ));
    expect(popups, [false]);
    // A new worker reads the same option.
    await actions.start();
    expect(popups, [false, false]);

    await actions.clicked(tabs.tabs.first);
    expect(remote.calls, ['saveAll 2']);
    expect(tabs.tabs, isEmpty);
  });

  test('GH109-AC18: the menu and the shortcuts save one tab or all '
      'tabs', () async {
    await actions.run(ToolbarActions.saveTab, tabs.tabs.first);
    expect(remote.calls, ['save https://example.com/1']);
    expect(tabs.tabs, hasLength(2));

    await actions.run(ToolbarActions.saveAllTabs, tabs.tabs.first);
    expect(remote.calls.last, startsWith('update'));
    expect(tabs.tabs, isEmpty);

    tabs.events.clear();
    await actions.run(ToolbarActions.openAtode, null);
    expect(tabs.events, ['open https://atode.example/#sessions']);
    // With no tab there is nothing to save.
    await actions.run(ToolbarActions.saveTab, null);
    await actions.run('unknown', null);
  });

  test('the options page reads and writes the options through the '
      'worker', () async {
    final commands = plainWorker(toolbar: actions);
    final controller = TabOptionsController(commands.handle);
    await controller.start();
    expect(controller.state!.keepTabs, isFalse);
    await controller.set((
      clickSavesAll: true,
      keepTabs: true,
      closePinned: false,
    ));
    expect(popups, [false]);
    expect(controller.state!.clickSavesAll, isTrue);
    expect((await options.read()).keepTabs, isTrue);
  });

  test('a stored value that is not readable gives the defaults', () async {
    final area = FakeStorageArea();
    await area.set(TabOptionsStore.key, 'x');
    expect((await TabOptionsStore(area).read()).clickSavesAll, isFalse);
  });
}
