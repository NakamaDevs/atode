import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/navigation_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

/// The style of text that is less important than the text near it.
TextStyle mutedStyle(ShadThemeData theme) =>
    theme.textTheme.muted.copyWith(color: theme.colorScheme.mutedForeground);

/// The space between the edge of the screen and the content.
const pageInset = AtodeNavigationTokens.phoneGutter;

/// The colors and sizes that the apps share with the web app (GH-133).
AtodeNavigationTokens tokensOf(BuildContext context) =>
    AtodeNavigationTokens(ShadTheme.of(context).brightness);

/// The style of the title of a row, as on the phone width of the web app.
TextStyle rowTitleStyle(ShadThemeData theme) => theme.textTheme.small.copyWith(
  fontSize: 14,
  height: 1.32,
  fontWeight: FontWeight.w600,
  color: theme.colorScheme.foreground,
);

/// The style of the line below the title of a row.
TextStyle rowMetaStyle(ShadThemeData theme) =>
    mutedStyle(theme).copyWith(fontSize: 12, height: 1.4);

/// The day of [time] on this phone, such as "Dec 24".
String shortDate(DateTime time) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final day = time.toLocal();
  return '${months[day.month - 1]} ${day.day}';
}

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
          style: rowTitleStyle(theme),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 5),
        Text(
          host,
          style: rowMetaStyle(theme),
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
          : Border(top: BorderSide(color: tokensOf(context).line)),
    ),
    child: Padding(padding: const EdgeInsets.only(top: 1), child: child),
  );
}

/// Whether the screen is low, as a phone in landscape. The parts above a
/// list then take less room.
bool isLow(BuildContext context) => MediaQuery.sizeOf(context).height < 500;

/// One view below the navigation: the heading with its actions, the body,
/// and an optional part at the bottom.
class DestinationView extends StatelessWidget {
  const DestinationView({
    super.key,
    required this.title,
    required this.body,
    this.count,
    this.leading,
    this.actions = const [],
    this.bottom,
  });

  final String title;

  /// The number of items, or null when the view has no list.
  final int? count;
  final Widget body;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? bottom;

  /// [value] with a comma between each three digits.
  static String grouped(int value) =>
      '$value'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    final low = isLow(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            leading == null ? pageInset : 10,
            low ? 6 : 18,
            10,
            low ? 6 : 12,
          ),
          // The heading is large already. With the largest text of the
          // system it would fill the screen of a phone.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: Row(
              children: [
                if (leading case final leading?) ...[
                  leading,
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            key: const ValueKey('heading'),
                            maxLines: low ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.h3.copyWith(
                              fontSize: 26,
                              height: 1.2,
                              letterSpacing: -1,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (count case final count?) ...[
                        const SizedBox(width: 13),
                        ShadBadge.secondary(
                          backgroundColor: tokens.chip,
                          foregroundColor: tokens.subtle,
                          child: Text(
                            grouped(count),
                            key: const ValueKey('count'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
        Expanded(child: body),
        ?bottom,
      ],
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
    this.size = AtodeNavigationTokens.target,
  });

  /// The width and the height of the button.
  final double size;

  final Key buttonKey;
  final String label;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ShadTooltip(
    // By default a tap shows the tooltip too, and it stays over the page.
    hoverStrategies: const ShadHoverStrategies(
      hover: {ShadHoverStrategy.onLongPressStart},
      unhover: {
        ShadHoverStrategy.onLongPressUp,
        ShadHoverStrategy.onLongPressEnd,
        ShadHoverStrategy.onLongPressCancel,
        ShadHoverStrategy.onTapOutside,
      },
    ),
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
          width: size,
          height: size,
          icon: icon,
          onPressed: onPressed,
          // Without a callback, the button does not report a long press,
          // and the tooltip does not show.
          onLongPress: () {},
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
  const EdgeSwipeBack({super.key, required this.child, this.enabled = true});

  /// The width of the edge that takes the swipe.
  static const edge = 20.0;

  /// How far the finger must move to the right.
  static const distance = 60.0;

  final Widget child;

  /// Whether the view has a Back. Without one, [child] gets each swipe.
  final bool enabled;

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
        if (widget.enabled)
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
