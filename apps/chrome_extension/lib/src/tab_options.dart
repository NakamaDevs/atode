import 'package:atode_local/atode_local.dart';

/// What the person chose for "Save all tabs" (GH-109).
typedef TabOptions = ({
  /// A click on the toolbar button saves all tabs of the window. If false,
  /// the click opens the popup, which saves nothing by itself (GH-101).
  bool clickSavesAll,

  /// The saved tabs stay open.
  bool keepTabs,

  /// The saved pinned tabs close too.
  bool closePinned,
});

/// The [TabOptions] in `chrome.storage.local`.
final class TabOptionsStore {
  TabOptionsStore(this.area);

  static const key = 'atode.tabs.v1';

  static const TabOptions defaults = (
    clickSavesAll: false,
    keepTabs: false,
    closePinned: false,
  );

  final StorageArea area;

  /// The stored options. A value that is not readable gives [defaults].
  Future<TabOptions> read() async => tabOptionsFromJson(await area.get(key));

  Future<void> write(TabOptions options) =>
      area.set(key, tabOptionsToJson(options));
}

Map<String, Object?> tabOptionsToJson(TabOptions options) => {
  'clickSavesAll': options.clickSavesAll,
  'keepTabs': options.keepTabs,
  'closePinned': options.closePinned,
};

TabOptions tabOptionsFromJson(Object? json) {
  bool flag(String name) => json is Map && json[name] == true;
  return (
    clickSavesAll: flag('clickSavesAll'),
    keepTabs: flag('keepTabs'),
    closePinned: flag('closePinned'),
  );
}

/// The "Tabs" part of the options page. Each change goes to the worker at
/// once, because the worker sets what a click does.
final class TabOptionsController {
  TabOptionsController(this.send);

  /// Sends a message to the worker and returns its reply.
  final Future<Map<String, Object?>> Function(Map<String, Object?> message)
  send;

  /// The stored options, or null before the worker answers.
  TabOptions? state;

  String? notice;

  /// Called after every change of [state].
  void Function()? onChange;

  Future<void> start() => _ask({'type': 'tabOptions'});

  Future<void> set(TabOptions options) =>
      _ask({'type': 'setTabOptions', 'options': tabOptionsToJson(options)});

  Future<void> _ask(Map<String, Object?> message) async {
    try {
      final reply = await send(message);
      if (reply['options'] case final Map<Object?, Object?> options) {
        state = tabOptionsFromJson(options);
        notice = null;
      } else {
        notice = '${reply['error'] ?? 'The extension did not answer.'}';
      }
    } on Object {
      notice = 'The extension did not answer.';
    }
    onChange?.call();
  }
}
