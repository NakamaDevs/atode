import 'package:atode_core/atode_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

/// The style of text that is less important than the text near it.
TextStyle mutedStyle(ShadThemeData theme) =>
    theme.textTheme.muted.copyWith(color: theme.colorScheme.mutedForeground);

/// The title of a link in at most two lines, and its host.
class LinkText extends StatelessWidget {
  const LinkText({super.key, required this.link});

  final Link link;

  @override
  Widget build(BuildContext context) => _TwoTexts(
    title: link.title.isEmpty ? link.url : link.title,
    host: Uri.tryParse(link.url)?.host ?? '',
  );
}

class _TwoTexts extends StatelessWidget {
  const _TwoTexts({required this.title, required this.host});

  final String title;
  final String host;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      // The rows of a list have one height. A title of one line is in the
      // middle of its row.
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          title,
          style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w500),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          host,
          style: mutedStyle(theme),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// A row with the tallest content, a title of two lines. A list gives each
/// row the height of this one, so a far scroll builds only the rows that it
/// shows (GH108-AC1). It grows with the text size of the system.
class RowPrototype extends StatelessWidget {
  const RowPrototype({super.key, required this.padding});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SeparatedRow(
    first: false,
    child: Padding(
      padding: padding,
      child: const _TwoTexts(title: 'A\nA', host: 'a'),
    ),
  );
}

/// A list row with a line above it, except the [first] row.
class SeparatedRow extends StatelessWidget {
  const SeparatedRow({super.key, required this.first, required this.child});

  final bool first;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: first
          ? null
          : Border(
              top: BorderSide(color: ShadTheme.of(context).colorScheme.border),
            ),
    ),
    child: Padding(padding: const EdgeInsets.only(top: 1), child: child),
  );
}

/// One screen: the bar at the top, the body, and an optional part at the
/// bottom. It keeps clear of the system bars and of the keyboard.
class AppScreen extends StatelessWidget {
  const AppScreen({
    super.key,
    required this.title,
    required this.body,
    this.leading,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final Widget body;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The icons of the status bar must stand out against the page.
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
      child: ColoredBox(
        color: theme.colorScheme.background,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: [
                      if (leading case final leading?) ...[
                        leading,
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: theme.textTheme.h4,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      ...actions,
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  bottom: bottom == null,
                  child: body,
                ),
              ),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

/// A button with an icon only. [label] is its tooltip and its semantic
/// label (GH60-AC15), and [buttonKey] is the key that the tests use.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.buttonKey,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final Key buttonKey;
  final String label;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ShadTooltip(
    builder: (context) => Text(label),
    // The label is here and not in `semanticLabel` of the button: that
    // parameter gives a node with the label and no tap action, so a
    // screen reader and the E2E could not press the button.
    child: Semantics(
      container: true,
      label: label,
      button: true,
      enabled: true,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: ShadIconButton.ghost(
          key: buttonKey,
          icon: icon,
          onPressed: onPressed,
        ),
      ),
    ),
  );
}

/// A text field with its name above it. A tap on the name puts the cursor
/// in the field (GH60-AC15). For a screen reader and the E2E, the name is
/// the label of the field, as it was with the Material field.
class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    required this.focusNode,
    required this.child,
  });

  final String label;
  final FocusNode focusNode;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: focusNode.requestFocus,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: ExcludeSemantics(
            child: Text(label, style: ShadTheme.of(context).textTheme.small),
          ),
        ),
      ),
      Semantics(label: label, child: child),
    ],
  );
}

/// The reason that a dialog did not take a value.
class ErrorLine extends StatelessWidget {
  const ErrorLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: theme.textTheme.small.copyWith(
            color: theme.colorScheme.destructive,
          ),
        ),
      ),
    );
  }
}

/// On iOS, a swipe from the left edge goes back, as it did with the
/// Material page route. The page of shad has no such gesture.
class EdgeSwipeBack extends StatefulWidget {
  const EdgeSwipeBack({super.key, required this.child});

  /// The width of the edge that takes the swipe.
  static const edge = 20.0;

  /// How far the finger must move to the right.
  static const distance = 60.0;

  final Widget child;

  @override
  State<EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<EdgeSwipeBack> {
  var _moved = 0.0;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: EdgeSwipeBack.edge,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onHorizontalDragStart: (_) => _moved = 0,
            onHorizontalDragUpdate: (details) => _moved += details.delta.dx,
            onHorizontalDragEnd: (_) {
              if (_moved >= EdgeSwipeBack.distance) {
                Navigator.of(context).maybePop();
              }
            },
          ),
        ),
      ],
    );
  }
}

/// Starts [onSync] when the person pulls the list down (GH20-AC4). shad
/// has no pull-to-refresh, so this one reads the scroll position: the list
/// in [child] must bounce at its top. A spinner shows while the sync runs.
class PullToSync extends StatefulWidget {
  const PullToSync({super.key, required this.onSync, required this.child});

  /// How far the person must pull, in logical pixels.
  static const distance = 72.0;

  final Future<void> Function() onSync;
  final Widget child;

  @override
  State<PullToSync> createState() => _PullToSyncState();
}

class _PullToSyncState extends State<PullToSync> {
  var _syncing = false;

  /// False from the start of a sync until the list is back above the
  /// limit: one pull starts one sync.
  var _armed = true;

  bool _scrolled(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification.metrics.pixels > -PullToSync.distance) {
      _armed = true;
    } else if (_armed && !_syncing) {
      _armed = false;
      _sync();
    }
    return false;
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    try {
      await widget.onSync();
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      NotificationListener<ScrollNotification>(
        onNotification: _scrolled,
        child: widget.child,
      ),
      if (_syncing)
        const Positioned(
          top: 12,
          left: 0,
          right: 0,
          child: Center(
            child: SizedBox.square(
              key: ValueKey('syncing'),
              dimension: 20,
              child: ShadSpinner(),
            ),
          ),
        ),
    ],
  );
}
