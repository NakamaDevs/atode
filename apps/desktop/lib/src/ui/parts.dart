import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

/// The space between the edge of a page and its content.
const pageInset = 24.0;

/// The style of text that is less important than the text near it.
TextStyle mutedText(ShadThemeData theme) =>
    theme.textTheme.muted.copyWith(color: theme.colorScheme.mutedForeground);

/// The colors and sizes that the apps share with the web app (GH-133).
AtodeNavigationTokens tokensOf(BuildContext context) =>
    AtodeNavigationTokens(ShadTheme.of(context).brightness);

/// A button with an icon only. [label] is its tooltip and its semantic
/// label (GH60-AC9), and [buttonKey] is the key that the tests use.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.buttonKey,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
  });

  final Key buttonKey;
  final String label;
  final Widget icon;
  final FocusNode? focusNode;

  /// Null turns the button off.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ShadTooltip(
    builder: (context) => Text(label),
    // The label is here and not in `semanticLabel` of the button: that
    // parameter gives a node with the label and no tap action, so a
    // screen reader could not press the button.
    child: Semantics(
      container: true,
      label: label,
      button: true,
      enabled: onPressed != null,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: ShadIconButton.ghost(
          key: buttonKey,
          focusNode: focusNode,
          icon: icon,
          enabled: onPressed != null,
          onPressed: onPressed,
        ),
      ),
    ),
  );
}

/// The heading of a destination, with an optional [count].
class Headline extends StatelessWidget {
  const Headline(this.title, {super.key, this.count});

  final String title;

  /// The number of items, or null when the full number is not known.
  final int? count;

  /// [value] with a comma between each three digits.
  static String grouped(int value) =>
      '$value'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(pageInset, 24, pageInset, 16),
      child: Row(
        children: [
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                title,
                key: const Key('heading'),
                maxLines: 1,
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
              child: Text(grouped(count), key: const Key('count')),
            ),
          ],
        ],
      ),
    );
  }
}

/// A view that keeps its state while it is not [shown]. Hidden, it takes no
/// focus, no key, and no pointer.
class Kept extends StatelessWidget {
  const Kept({super.key, required this.shown, required this.child});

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
