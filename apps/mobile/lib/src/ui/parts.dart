import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

/// The style of text that is less important than the text near it.
TextStyle mutedStyle(ShadThemeData theme) =>
    theme.textTheme.muted.copyWith(color: theme.colorScheme.mutedForeground);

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
/// in the field (GH60-AC15).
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
        onTap: focusNode.requestFocus,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: ShadTheme.of(context).textTheme.small),
        ),
      ),
      child,
    ],
  );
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

  bool _scrolled(ScrollNotification notification) {
    if (notification.depth == 0 &&
        !_syncing &&
        notification.metrics.axis == Axis.vertical &&
        notification.metrics.pixels <= -PullToSync.distance) {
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
