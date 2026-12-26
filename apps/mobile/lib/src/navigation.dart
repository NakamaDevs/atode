import 'package:atode_theme/navigation_tokens.dart';
import 'package:flutter/painting.dart' show TextScaler;

/// The places of the app, in the order of the navigation (GH-136).
enum Destination {
  links('Saved links'),
  sessions('Sessions'),
  settings('Settings');

  const Destination(this.label);

  final String label;
}

/// The navigation that a screen shows.
enum NavigationLayout {
  tabs,

  /// A menu button that opens the vertical menu.
  drawer;

  /// The layout of a screen with [width]. Large text needs more room, so it
  /// counts as a narrower screen, as the zoom of a browser does (GH136-AC7).
  static NavigationLayout of(double width, TextScaler text) =>
      width / (text.scale(14) / 14) < AtodeNavigationTokens.wide
      ? drawer
      : tabs;
}
