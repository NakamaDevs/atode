import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// The icons and the site markers of the web app (GH-134). An app cannot
/// import another app, so this is a copy of the ones that the extension
/// shows. `scripts/test_web_theme.py` compares it with
/// `apps/web/lib/src/navigation_icons.dart`.
const _lines = {
  'links': 'M6 4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v17l-6-4-6 4Z',
  'sessions': 'm2 8 10-5 10 5-10 5Z M2 12l10 5 10-5M2 16l10 5 10-5',
  'settings': 'M4 6h4m4 0h8M4 12h10m4 0h2M4 18h2m4 0h10 M12 6a2 2 0 1 1-4 0 2 2 0 1 1 4 0M18 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0M10 18a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
  'tabs': 'M3 7h4l2-3h5l2 3h5v13H3ZM3 10h18',
  'up': 'M5 19 19 5M6 5h13v13',
  'search': 'M17 10.5A6.5 6.5 0 1 1 4 10.5a6.5 6.5 0 1 1 13 0M15.5 15.5 21 21',
  'archive': 'M3 4h18v4H3ZM5 8v12h14V8M10 12h4',
  'key': 'M11 10a4.5 4.5 0 1 0-2 7l3 1 3-3-1-2 2-2 2 1 3-3-4-4Z',
  'devices': 'M12 17H3V5h16v3M7 21h5M9 17v4M15 11h6v10h-6Z',
  'check': 'M4 12l5 5L20 6',
  // Only the extension has a button that marks a link unread.
  'unread': 'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0',
};

Component icon(String name) => svg(
  [path([], d: _lines[name]!)],
  classes: 'glyph',
  viewBox: '0 0 24 24',
  attributes: const {
    'aria-hidden': 'true',
    'focusable': 'false',
    'fill': 'none',
    'stroke': 'currentColor',
    'stroke-width': '1.8',
    'stroke-linecap': 'round',
    'stroke-linejoin': 'round',
  },
);

Component siteMark(String site) {
  // Use the same marker for a site in Saved links and every session.
  const colors = [
    'violet',
    'blue',
    'amber',
    'teal',
    'rose',
    'green',
    'indigo',
    'brown',
  ];
  final host = site.replaceFirst(RegExp(r'^www\.'), '');
  final seed = host.codeUnits.fold(0, (hash, c) => (31 * hash + c) % 997);
  return span(
    classes: 'site-mark ${colors[seed % colors.length]}',
    attributes: const {'aria-hidden': 'true'},
    [
      if (host.isEmpty)
        icon('links')
      else
        Component.text(String.fromCharCode(host.runes.first).toUpperCase()),
    ],
  );
}

Component sectionTitle(String name, String glyph) =>
    h2([icon(glyph), Component.text(name)]);

Component brandMark() => svg(
  [path([], d: 'M40 24h48v80L64 84l-24 20z')],
  classes: 'mark',
  viewBox: '8 8 112 112',
  attributes: const {'aria-hidden': 'true', 'fill': 'currentColor'},
);
