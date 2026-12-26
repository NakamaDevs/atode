import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../clipboard_url.dart';
import '../desktop_controller.dart';
import '../navigation.dart';
import 'atode_app.dart';
import 'parts.dart';
import 'sessions_view.dart';
import 'site_mark.dart' show tileRadius;

/// The three destinations with their navigation (GH-135).
///
/// Saved links stays in the tree while another destination shows, so its
/// search, its place, its selection, and its reader stay (GH133-AC12).
/// Sessions and Settings read their data only while they show.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.openUrl,
  });

  final DesktopController controller;
  final void Function(String url) openUrl;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _shown = Destination.links;

  /// The open session, and the destination that opened it.
  String? _session;
  var _sessionFrom = Destination.sessions;

  final _menuFocus = FocusNode(debugLabel: 'menu');
  final _linksFocus = FocusNode(
    debugLabel: 'saved links',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// The control in Saved links that had the focus last. It gets the focus
  /// again on the return, so the keys of the list work (GH133-AC12).
  FocusNode? _lastInLinks;

  DesktopController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_noteFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_noteFocus);
    _menuFocus.dispose();
    _linksFocus.dispose();
    super.dispose();
  }

  void _noteFocus() {
    if (_shown != Destination.links) return;
    final now = FocusManager.instance.primaryFocus;
    if (now != null && now.ancestors.contains(_linksFocus)) _lastInLinks = now;
  }

  void _go(Destination destination, {String? session}) {
    final back = destination == Destination.links && _shown != destination;
    setState(() {
      _sessionFrom = _shown;
      _shown = destination;
      _session = session;
    });
    // The links can take the focus only after this frame.
    if (back) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_lastInLinks?.context != null) _lastInLinks!.requestFocus();
      });
    }
  }

  void _closeSession() => _sessionFrom == Destination.links
      ? _go(Destination.links)
      : setState(() => _session = null);

  Future<void> _openMenu() async {
    final tokens = tokensOf(context);
    final chosen = await showShadSheet<Destination>(
      context: context,
      side: ShadSheetSide.left,
      barrierColor: tokens.ink.withValues(alpha: 0.42),
      builder: (context) => _Drawer(shown: _shown),
    );
    if (!mounted) return;
    if (chosen != null) _go(chosen);
    if (_shown != Destination.links || chosen == null) {
      // A wider window has no menu button.
      if (_menuFocus.context != null) _menuFocus.requestFocus();
    }
  }

  Future<void> _save() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    await showShadDialog<void>(
      context: context,
      builder: (context) => SaveDialog(
        controller: controller,
        initialUrl: urlFromClipboard(clipboard?.text) ?? '',
      ),
    );
  }

  List<Widget> get _actions => [
    IconAction(
      buttonKey: const Key('save-link'),
      label: 'Save a link',
      icon: const Icon(LucideIcons.plus),
      onPressed: _save,
    ),
    IconAction(
      buttonKey: const Key('sync-now'),
      label: 'Sync now',
      icon: controller.syncing
          ? const SizedBox.square(dimension: 16, child: ShadSpinner())
          : const Icon(LucideIcons.refreshCw),
      onPressed: controller.syncing ? null : controller.syncNow,
    ),
  ];

  Widget _navigation(NavigationLayout layout, double width) {
    final tokens = tokensOf(context);
    final line = BorderSide(color: tokens.line);
    return switch (layout) {
      NavigationLayout.tabs => Container(
        key: const Key('navigation-tabs'),
        height: AtodeNavigationTokens.bar,
        color: tokens.strip,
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
            ..._actions,
          ],
        ),
      ),
      NavigationLayout.sidebar => Container(
        key: const Key('navigation-sidebar'),
        width: railWidth(width),
        decoration: BoxDecoration(
          color: tokens.surface,
          border: Border(right: line),
        ),
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(padding: EdgeInsets.only(left: 12), child: _Brand()),
            const SizedBox(height: 36),
            Expanded(
              child: SingleChildScrollView(
                child: _Destinations(
                  shown: _shown,
                  layout: layout,
                  onSelected: _go,
                ),
              ),
            ),
            const ShadSeparator.horizontal(
              margin: EdgeInsets.symmetric(vertical: 12),
            ),
            Row(children: _actions),
          ],
        ),
      ),
      NavigationLayout.drawer => Container(
        key: const Key('navigation-drawer'),
        height: AtodeNavigationTokens.compactBar,
        decoration: BoxDecoration(
          color: tokens.surface,
          border: Border(bottom: line),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            IconAction(
              buttonKey: const Key('open-menu'),
              focusNode: _menuFocus,
              label: 'Open menu',
              icon: const Icon(LucideIcons.menu),
              onPressed: _openMenu,
            ),
            const SizedBox(width: 8),
            const _Brand(),
            const Spacer(),
            ..._actions,
          ],
        ),
      ),
    };
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final layout = NavigationLayout.of(width, controller.wideLayout);
      // One Flex for each layout, so the content keeps its state.
      return Flex(
        direction: layout == NavigationLayout.sidebar
            ? Axis.horizontal
            : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _navigation(layout, width),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _content()),
                StatusLine(
                  controller: controller,
                  // Settings shows the message itself.
                  message: _shown == Destination.settings
                      ? null
                      : controller.message,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _content() => Stack(
    fit: StackFit.expand,
    children: [
      _Kept(
        shown: _shown == Destination.links,
        child: Focus(
          focusNode: _linksFocus,
          child: LinksScreen(
            controller: controller,
            openUrl: widget.openUrl,
            onSession: (tag) => _go(Destination.sessions, session: tag),
          ),
        ),
      ),
      if (_shown == Destination.sessions) ...[
        // The list keeps its place below a session that it opened.
        if (_session == null || _sessionFrom == Destination.sessions)
          _Kept(
            key: const ValueKey('sessions'),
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
            key: const ValueKey('session'),
            controller: controller,
            openUrl: widget.openUrl,
            tag: tag,
            backLabel: _sessionFrom == Destination.links
                ? Destination.links.label
                : 'All sessions',
            onBack: _closeSession,
          ),
      ],
      if (_shown == Destination.settings)
        SettingsView(controller: controller, openUrl: widget.openUrl),
    ],
  );
}

/// A view that keeps its state while it is not [shown]. Hidden, it takes no
/// focus, no key, and no pointer.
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
            height: AtodeNavigationTokens.tab,
            gap: tabs ? 10 : 13,
            padding: EdgeInsets.symmetric(horizontal: tabs ? 20 : 16),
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
            // With large text, a long label ends with an ellipsis.
            child: Flexible(
              child: Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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

/// The navigation of a narrow window. It gives the selected destination.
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
    // A wider window shows the tabs or the sidebar again (GH135-AC5).
    if (_closed || MediaQuery.widthOf(context) < AtodeNavigationTokens.wide) {
      return;
    }
    _closed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _close();
    });
  }

  void _close([Destination? chosen]) => Navigator.of(context).pop(chosen);

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      key: const Key('drawer'),
      width: AtodeNavigationTokens.drawer,
      height: double.infinity,
      color: tokensOf(context).surface,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox(width: 8),
              const _Brand(),
              const Spacer(),
              IconAction(
                buttonKey: const Key('close-menu'),
                label: 'Close menu',
                icon: const Icon(LucideIcons.x),
                onPressed: _close,
              ),
            ],
          ),
          const SizedBox(height: 24),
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
  );
}

/// The mark and the name of the app.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final tokens = tokensOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size.square(30),
          painter: _MarkPainter(tokens.brand, tokens.onPrimary),
        ),
        const SizedBox(width: 11),
        Text(
          'Atode',
          style: ShadTheme.of(context).textTheme.h4.copyWith(
            fontSize: 21,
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
