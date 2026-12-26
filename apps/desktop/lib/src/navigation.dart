import 'package:atode_cli/atode_cli.dart' show StorageArea;
import 'package:atode_theme/navigation_tokens.dart';

/// The places of the app, in the order of the navigation (GH-135).
enum Destination {
  links('Saved links'),
  sessions('Sessions'),
  settings('Settings');

  const Destination(this.label);

  final String label;
}

/// The navigation that the reader chose for a wide window.
enum WideLayout {
  tabs('Top tabs'),
  sidebar('Left sidebar');

  const WideLayout(this.label);

  final String label;
}

/// The navigation that a window shows.
enum NavigationLayout {
  tabs,
  sidebar,
  drawer;

  /// The layout of a window with [width]. The sidebar needs room for the
  /// list and the details next to it, so that no pane is narrower than with
  /// tabs (GH135-AC3).
  static NavigationLayout of(double width, WideLayout choice) {
    if (width < AtodeNavigationTokens.wide) return drawer;
    return choice == WideLayout.sidebar &&
            width - railWidth(width) >= AtodeNavigationTokens.wide
        ? sidebar
        : tabs;
  }
}

/// The width of the sidebar in a window with [width].
double railWidth(double width) => (width * 0.18).clamp(
  AtodeNavigationTokens.railMin,
  AtodeNavigationTokens.railMax,
);

/// Keeps the [WideLayout] on this computer (GH135-AC4).
final class WideLayoutStore {
  WideLayoutStore(this.area);

  static const storageKey = 'atode.desktop.navigation.v1';

  final StorageArea area;

  /// The stored choice, or the tabs for a value that is not valid.
  Future<WideLayout> read() async {
    final value = await area.get(storageKey);
    return WideLayout.values.where((one) => one.name == value).firstOrNull ??
        WideLayout.tabs;
  }

  Future<void> write(WideLayout layout) => area.set(storageKey, layout.name);
}
