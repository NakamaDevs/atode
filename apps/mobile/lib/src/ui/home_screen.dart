import 'dart:math';

import 'package:atode_theme/navigation_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import '../mobile_controller.dart';
import '../navigation.dart';
import 'archive_view.dart';
import 'atode_app.dart' show LinksView;
import 'parts.dart';
import 'sessions_view.dart';
import 'settings_view.dart';
import 'site_mark.dart' show tileRadius;

/// The three destinations with their navigation, and the status lines below
/// them (GH-136).
///
/// Saved links stays in the tree while another destination shows, so it
/// keeps its place (GH136-AC5). The archive and an open session show inside
/// their destination, so [PopScope] gives Back its meaning.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.openLink,
    required this.linkActions,
    required this.browsers,
    required this.openRow,
    required this.defaultServerUrl,
  });

  final MobileController controller;

  /// Opens a saved link outside the app (GH-85).
  final LinkLauncher openLink;

  /// The browsers and the share sheet of the swipe actions (GH-85).
  final LinkActions linkActions;

  /// The installed browsers, in the order of the buttons.
  final List<WebBrowser> browsers;

  /// The row whose swipe buttons show: one row at a time.
  final ValueNotifier<Object?> openRow;

  /// The server URL in Settings when no server is saved (GH-87).
  final String defaultServerUrl;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _shown = Destination.links;

  /// Whether Saved links shows the archive.
  var _archive = false;

  /// The open session, and the destination that opened it.
  String? _session;
  var _sessionFrom = Destination.sessions;

  MobileController get controller => widget.controller;

  bool get _hasBack => _shown != Destination.links || _archive;

  /// Selecting a destination always shows its first view.
  void _go(Destination destination, {String? session}) {
    widget.openRow.value = null;
    setState(() {
      _sessionFrom = _shown;
      _shown = destination;
      _session = session;
      _archive = false;
    });
  }

  void _back() {
    if (_session != null && _sessionFrom == Destination.sessions) {
      widget.openRow.value = null;
      setState(() => _session = null);
    } else {
      _go(Destination.links);
    }
  }

  Future<void> _openMenu() async {
    final chosen = await showShadSheet<Destination>(
      context: context,
      side: ShadSheetSide.left,
      barrierColor: tokensOf(context).ink.withValues(alpha: 0.42),
      builder: (context) => _Drawer(shown: _shown),
    );
    if (mounted && chosen != null) _go(chosen);
  }

  Widget _navigation(NavigationLayout layout) {
    final tokens = tokensOf(context);
    return switch (layout) {
      NavigationLayout.tabs => ColoredBox(
        key: const ValueKey('navigation-tabs'),
        color: tokens.strip,
        child: SafeArea(
          bottom: false,
          child: Container(
            height: AtodeNavigationTokens.bar,
            padding: const EdgeInsets.symmetric(horizontal: pageInset),
            child: Row(
              children: [
                const _Brand(),
                const SizedBox(width: 32),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: _Destinations(
                      shown: _shown,
                      layout: layout,
                      onSelected: _go,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      NavigationLayout.drawer => DecoratedBox(
        key: const ValueKey('navigation-drawer'),
        decoration: BoxDecoration(
          color: tokens.surface,
          border: Border(bottom: BorderSide(color: tokens.line)),
        ),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: AtodeNavigationTokens.compactBar,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                IconAction(
                  buttonKey: const ValueKey('open-menu'),
                  label: 'Open menu',
                  icon: const Icon(LucideIcons.menu, size: 22),
                  onPressed: _openMenu,
                ),
                const SizedBox(width: 8),
                const _Brand(compact: true),
              ],
            ),
          ),
        ),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final layout = NavigationLayout.of(
      MediaQuery.widthOf(context),
      MediaQuery.textScalerOf(context),
    );
    final lines = [?controller.status, ?controller.syncLine];
    return PopScope(
      canPop: !_hasBack,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // The icons of the status bar must stand out against the page.
        value: SystemUiOverlayStyle(
          statusBarColor: const Color(0x00000000),
          statusBarBrightness: dark ? Brightness.dark : Brightness.light,
          statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        ),
        child: ColoredBox(
          color: theme.colorScheme.background,
          child: Padding(
            // The keyboard.
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: EdgeSwipeBack(
              enabled: _hasBack,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _navigation(layout),
                  Expanded(
                    child: SafeArea(
                      top: false,
                      bottom: lines.isEmpty,
                      child: _content(),
                    ),
                  ),
                  if (lines.isNotEmpty) _StatusLines(lines),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content() => Stack(
    fit: StackFit.expand,
    children: [
      _Kept(
        shown: _shown == Destination.links && !_archive,
        child: LinksView(
          controller: controller,
          openLink: widget.openLink,
          linkActions: widget.linkActions,
          browsers: widget.browsers,
          openRow: widget.openRow,
          onArchive: () {
            widget.openRow.value = null;
            setState(() => _archive = true);
          },
          onSession: (tag) => _go(Destination.sessions, session: tag),
        ),
      ),
      if (_archive) ArchiveView(controller: controller, onBack: _back),
      if (_shown == Destination.sessions) ...[
        // The list keeps its place below a session that it opened.
        if (_session == null || _sessionFrom == Destination.sessions)
          _Kept(
            key: const ValueKey('sessions-view'),
            shown: _session == null,
            child: SessionsView(
              controller: controller,
              onOpen: (tag) => setState(() {
                _sessionFrom = Destination.sessions;
                _session = tag;
              }),
            ),
          ),
        if (_session case final tag?)
          SessionView(
            key: const ValueKey('session-view'),
            controller: controller,
            openLink: widget.openLink,
            linkActions: widget.linkActions,
            browsers: widget.browsers,
            openRow: widget.openRow,
            tag: tag,
            onBack: _back,
          ),
      ],
      if (_shown == Destination.settings)
        SettingsView(
          controller: controller,
          defaultServerUrl: widget.defaultServerUrl,
          openLink: widget.openLink,
        ),
    ],
  );
}

/// A view that keeps its state while it is not [shown]. Hidden, it takes no
/// focus and no touch, and a screen reader does not find it.
class _Kept extends StatelessWidget {
  const _Kept({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: !shown,
    child: TickerMode(
      enabled: shown,
      child: ExcludeFocus(excluding: !shown, child: child),
    ),
  );
}

/// The result of the last share, and the state of the sync.
class _StatusLines extends StatelessWidget {
  const _StatusLines(this.lines);

  final List<String> lines;

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const ValueKey('status'),
    color: ShadTheme.of(context).colorScheme.muted,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: pageInset,
          vertical: isLow(context) ? 4 : 12,
        ),
        // The lines must leave room for the list, so their size has a limit.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: isLow(context) ? 1.4 : 2,
          child: isLow(context)
              ? Text(lines.join(' · '))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final line in lines) Text(line)],
                ),
        ),
      ),
    ),
  );
}

/// The three destinations: in a row for the tabs, else in a column.
class _Destinations extends StatelessWidget {
  const _Destinations({
    required this.shown,
    required this.layout,
    required this.onSelected,
  });

  final Destination shown;
  final NavigationLayout layout;
  final ValueChanged<Destination> onSelected;

  static IconData _icon(Destination destination) => switch (destination) {
    Destination.links => LucideIcons.bookmark,
    Destination.sessions => LucideIcons.layers,
    Destination.settings => LucideIcons.slidersHorizontal,
  };

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    final tabs = layout == NavigationLayout.tabs;

    Widget button(Destination destination) {
      final selected = destination == shown;
      final color = selected ? tokens.active : tokens.subtle;
      final background = !selected
          ? null
          : tabs
          ? tokens.page
          : tokens.selected;
      final one = MergeSemantics(
        child: Semantics(
          selected: selected,
          child: ShadButton.ghost(
            key: Key('open-${destination.name}'),
            // In the menu, the button grows with a label of more lines.
            height: tabs ? AtodeNavigationTokens.tab : 0,
            gap: tabs ? 10 : 13,
            padding: EdgeInsets.symmetric(
              horizontal: tabs ? 20 : 16,
              vertical: tabs ? 0 : 14,
            ),
            mainAxisAlignment: MainAxisAlignment.start,
            backgroundColor: background,
            hoverBackgroundColor: background ?? tokens.chip,
            foregroundColor: color,
            hoverForegroundColor: selected
                ? color
                : theme.colorScheme.foreground,
            decoration: ShadDecoration(
              border: ShadBorder(
                radius: tabs
                    ? const BorderRadius.vertical(
                        top: Radius.circular(AtodeNavigationTokens.tabRadius),
                      )
                    : BorderRadius.circular(tileRadius),
              ),
            ),
            textStyle: theme.textTheme.small.copyWith(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
            leading: Icon(_icon(destination), size: AtodeNavigationTokens.icon),
            onPressed: () => onSelected(destination),
            child: Flexible(
              child: Text(
                destination.label,
                maxLines: tabs ? 1 : null,
                overflow: tabs ? TextOverflow.ellipsis : null,
              ),
            ),
          ),
        ),
      );
      return tabs && selected
          ? CustomPaint(painter: _TabFeet(tokens.page), child: one)
          : one;
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Main',
      child: Flex(
        key: const Key('destinations'),
        direction: tabs ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: tabs
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.stretch,
        spacing: tabs ? 3 : 5,
        children: [
          for (final destination in Destination.values)
            if (tabs)
              Flexible(child: button(destination))
            else
              button(destination),
        ],
      ),
    );
  }
}

/// The two curves that join the selected tab to the page.
class _TabFeet extends CustomPainter {
  const _TabFeet(this.color);

  final Color color;

  static const _size = 13.0;

  @override
  void paint(Canvas canvas, Size size) {
    const round = Radius.circular(_size);
    final bottom = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(0, bottom - _size)
        ..arcToPoint(Offset(-_size, bottom), radius: round)
        ..lineTo(0, bottom)
        ..close()
        ..moveTo(size.width, bottom - _size)
        ..arcToPoint(
          Offset(size.width + _size, bottom),
          radius: round,
          clockwise: false,
        )
        ..lineTo(size.width, bottom)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TabFeet old) => old.color != color;
}

/// The menu of a narrow screen. It gives the selected destination.
class _Drawer extends StatefulWidget {
  const _Drawer({required this.shown});

  final Destination shown;

  @override
  State<_Drawer> createState() => _DrawerState();
}

class _DrawerState extends State<_Drawer> {
  var _closed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A wider screen shows the tabs (GH136-AC6).
    final layout = NavigationLayout.of(
      MediaQuery.widthOf(context),
      MediaQuery.textScalerOf(context),
    );
    if (_closed || layout == NavigationLayout.drawer) return;
    _closed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _close();
    });
  }

  void _close([Destination? chosen]) => Navigator.of(context).pop(chosen);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    final notch = MediaQuery.paddingOf(context).left;
    // On iOS, the swipe that goes back closes the menu (GH136-AC3).
    return EdgeSwipeBack(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          key: const ValueKey('drawer'),
          width: notch + min(AtodeNavigationTokens.drawer, width * 0.86),
          height: double.infinity,
          color: tokensOf(context).surface,
          child: SafeArea(
            right: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 10),
                      const _Brand(),
                      const Spacer(),
                      IconAction(
                        buttonKey: const ValueKey('close-menu'),
                        label: 'Close menu',
                        icon: const Icon(LucideIcons.x),
                        onPressed: _close,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Expanded(
                    child: SingleChildScrollView(
                      child: _Destinations(
                        shown: widget.shown,
                        layout: NavigationLayout.drawer,
                        onSelected: _close,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark and the name of the app.
class _Brand extends StatelessWidget {
  const _Brand({this.compact = false});

  /// Whether it is in the bar of a narrow screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = tokensOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size.square(compact ? 25 : 30),
          painter: _MarkPainter(tokens.brand, tokens.onPrimary),
        ),
        SizedBox(width: compact ? 8 : 11),
        Text(
          'Atode',
          // The name is a part of the mark, so it does not grow.
          textScaler: TextScaler.noScaling,
          style: ShadTheme.of(context).textTheme.h4.copyWith(
            fontSize: compact ? 19 : 21,
            letterSpacing: -0.8,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// The mark of the web app: a bookmark on a tile.
class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.tile, this.mark);

  final Color tile;
  final Color mark;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(size.width / 4)),
        Paint()..color = tile,
      )
      // The shape has the coordinates of the SVG: from 8 to 120.
      ..scale(size.width / 112)
      ..translate(-8, -8)
      ..drawPath(
        Path()..addPolygon(const [
          Offset(40, 24),
          Offset(88, 24),
          Offset(88, 104),
          Offset(64, 84),
          Offset(40, 104),
        ], true),
        Paint()..color = mark,
      );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.tile != tile || old.mark != mark;
}
