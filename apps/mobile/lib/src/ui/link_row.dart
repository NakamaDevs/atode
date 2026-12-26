import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/navigation_tokens.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import 'parts.dart';
import 'sessions_view.dart' show SessionLabel;
import 'site_mark.dart';
import 'swipe_actions.dart';

/// Opens [url] in the default browser (GH-85). When the link does not open,
/// a message says so: a tap never does nothing.
Future<OpenLinkResult> openLinkOrTell(
  BuildContext context,
  String url,
  LinkLauncher openLink,
) async {
  final result = await openSavedLink(url, openLink);
  if (context.mounted) {
    _tellNotOpened(
      context,
      result,
      'Try again, or check your default browser in Settings.',
    );
  }
  return result;
}

/// Says that a link did not open. [retry] says what the person can do.
void _tellNotOpened(BuildContext context, OpenLinkResult result, String retry) {
  if (result == OpenLinkResult.opened) return;
  ShadToaster.maybeOf(context)?.show(
    ShadToast.destructive(
      key: const ValueKey('open-link-error'),
      title: const Text('Could not open the link'),
      description: Text(switch (result) {
        OpenLinkResult.notSupported => 'Atode opens only web links.',
        _ => retry,
      }),
    ),
  );
}

/// The sizes of a link row. Each row of a list has the same height, and it
/// grows with the text size of the system.
class RowSizes {
  RowSizes(BuildContext context) : _text = MediaQuery.textScalerOf(context);

  final TextScaler _text;

  /// The space between the title and the line below it.
  static const _gap = 5.0;

  double get _meta => _text.scale(12) * 1.4;

  /// The end of a title of two lines.
  double get titleEnd => 7 + _text.scale(14) * 1.32 * 2;

  /// The top of the line with the host and the session.
  double get metaTop => titleEnd + _gap;

  /// [SeparatedRow] adds the pixel of its line.
  double get height => max(
    AtodeNavigationTokens.compactRow - 1,
    (metaTop + _meta + 21).ceilToDouble(),
  );

  /// The top of the part that takes a tap on the session. A finger needs
  /// more than the text.
  double get sessionTop => min(metaTop, height - SessionLabel.target);

  /// Whether the row has no room for the text of the state and the date.
  bool get compact => _text.scale(10) > 13;

  /// The width of the state and the date.
  double get state => compact ? 14 : 20 + _text.scale(48);
}

/// A row with the height of each [LinkRow] of a list (GH108-AC1).
class LinkRowPrototype extends StatelessWidget {
  const LinkRowPrototype({super.key});

  @override
  Widget build(BuildContext context) => SeparatedRow(
    first: false,
    child: SizedBox(height: RowSizes(context).height),
  );
}

/// A link in a list. A tap opens it. The session has its own tap.
///
/// With [linkActions], a swipe shows the browsers, Share, and Copy link
/// (GH-121).
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.link,
    required this.openLink,
    this.onSession,
    this.linkActions,
    this.browsers = const [],
    this.openRow,
  });

  final Link link;
  final LinkLauncher openLink;

  /// Opens the session of the link. With null, the row does not name it.
  final void Function(String tag)? onSession;

  /// The platform side of the swipe actions. Null gives a row with no swipe.
  final LinkActions? linkActions;

  /// The installed browsers, in the order of the buttons.
  final List<WebBrowser> browsers;

  /// The row whose swipe buttons show: one row at a time.
  final ValueNotifier<Object?>? openRow;

  Future<void> _open(BuildContext context) =>
      openLinkOrTell(context, link.url, openLink);

  /// Opens the link in [browser], from a swipe to the right.
  Future<void> _openIn(
    BuildContext context,
    WebBrowser browser,
    LinkActions actions,
  ) async {
    final result = await openSavedLinkIn(link.url, browser, actions);
    if (!context.mounted) return;
    if (result == OpenLinkResult.httpsOnly) {
      // Say why, and say what works: the row opens the default browser.
      ShadToaster.maybeOf(context)?.show(
        ShadToast(
          key: const ValueKey('browser-https-only'),
          title: Text('${browser.name} opens only https links from Atode'),
          description: const Text(
            'This link uses http. Tap the link to open it in your default '
            'browser.',
          ),
        ),
      );
      return;
    }
    _tellNotOpened(
      context,
      result,
      'Try again, or check that ${browser.name} is '
      'installed.',
    );
  }

  /// Shows the share sheet, from a swipe to the left.
  Future<void> _share(BuildContext context, LinkActions actions) async {
    final result = await shareSavedLink(link.url, actions);
    if (!context.mounted || result == OpenLinkResult.opened) return;
    ShadToaster.maybeOf(context)?.show(
      const ShadToast.destructive(
        key: ValueKey('share-link-error'),
        title: Text('Could not share the link'),
        description: Text('Try again.'),
      ),
    );
  }

  /// Copies the URL, from a swipe to the left.
  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: link.url));
    if (!context.mounted) return;
    ShadToaster.maybeOf(context)?.show(
      const ShadToast(key: ValueKey('link-copied'), title: Text('Link copied')),
    );
  }

  static IconData _browserIcon(String id) => switch (id) {
    'safari' => LucideIcons.compass,
    'brave' || 'com.brave.browser' => LucideIcons.shield,
    _ => LucideIcons.globe,
  };

  @override
  Widget build(BuildContext context) {
    final linkActions = this.linkActions;
    // A swipe to the right shows the browsers, the default first.
    final startActions = [
      if (linkActions != null)
        for (final browser in browsers)
          SwipeAction(
            id: 'open-in-${browser.id}',
            label: browser.name,
            icon: _browserIcon(browser.id),
            onPressed: () => _openIn(context, browser, linkActions),
          ),
    ];
    // A swipe to the left shows the share sheet and the copy button.
    final endActions = [
      if (linkActions != null) ...[
        SwipeAction(
          id: 'share',
          label: 'Share',
          icon: LucideIcons.share,
          onPressed: () => _share(context, linkActions),
        ),
        SwipeAction(
          id: 'copy',
          label: 'Copy link',
          icon: LucideIcons.copy,
          onPressed: () => _copy(context),
        ),
      ],
    ];
    final row = _content(
      context,
      linkActions == null
          ? null
          : swipeSemanticsActions([...startActions, ...endActions]),
    );
    if (linkActions == null) return row;
    // The session moves with the row, so a swipe can start on it.
    return SwipeActions(
      key: const ValueKey('link-swipe'),
      group: openRow,
      startActions: startActions,
      endActions: endActions,
      child: row,
    );
  }

  Widget _content(
    BuildContext context,
    Map<CustomSemanticsAction, VoidCallback>? actions,
  ) {
    final theme = ShadTheme.of(context);
    final sizes = RowSizes(context);
    final title = link.title.isEmpty ? link.url : link.title;
    final host = Uri.tryParse(link.url)?.host ?? '';
    final state = ReadingState.of(link);
    const textStart = pageInset + AtodeNavigationTokens.compactTile + 10;
    final textEnd = pageInset + sizes.state + 8;
    return SizedBox(
      height: sizes.height,
      child: Stack(
        children: [
          Positioned.fill(
            // One node for the row: it reads the title, a line break, and
            // the host, as the Material list tile did (GH60-AC15), then the
            // state. It is a link with a tap action, so a screen reader and
            // the E2E can open it (GH-85). The swipe buttons are custom
            // actions of the same node. The state is not the `value` of the
            // node, because Android reads the value before the title.
            child: Semantics(
              key: const ValueKey('link-row'),
              container: true,
              link: true,
              label: '$title\n$host\n${state.label}',
              onTap: () => _open(context),
              customSemanticsActions: actions,
              excludeSemantics: true,
              child: GestureDetector(
                // The whole row takes the tap, the space between the lines
                // too.
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () => _open(context),
                // A long press is not a tap: without this, the tap fires
                // when the finger lifts after a long press.
                onLongPress: () {},
                child: Stack(
                  children: [
                    Positioned(
                      left: pageInset,
                      top: 0,
                      bottom: 0,
                      child: Center(child: SiteMark(host)),
                    ),
                    Positioned(
                      left: textStart,
                      right: textEnd,
                      top: 0,
                      height: sizes.titleEnd,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          title,
                          style: rowTitleStyle(theme),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    Positioned(
                      right: pageInset,
                      top: 0,
                      bottom: 0,
                      width: sizes.state,
                      child: _StateAndDate(
                        link: link,
                        state: state,
                        compact: sizes.compact,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: textStart,
            right: textEnd,
            top: sizes.sessionTop,
            bottom: 0,
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    // A tap on the host reaches the row below it.
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: sizes.metaTop - sizes.sessionTop,
                          ),
                          child: Text(
                            host,
                            style: rowMetaStyle(theme),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if ((sessionTagOf(link), onSession) case (
                    final tag?,
                    final open?,
                  ))
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        // Room for the full name that the extension gives
                        // by default.
                        maxWidth: max(
                          SessionLabel.target,
                          constraints.maxWidth * 0.65,
                        ),
                      ),
                      child: SessionLabel(
                        tag: tag,
                        more: link.tags.where(isSessionTag).length - 1,
                        top: sizes.metaTop - sizes.sessionTop,
                        onPressed: () => open(tag),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether a link is unread, read, or archived.
enum ReadingState {
  unread('Unread', null),
  read('Read', LucideIcons.check),
  archived('Archived', LucideIcons.archive);

  const ReadingState(this.label, this.icon);

  factory ReadingState.of(Link link) => link.isArchived
      ? archived
      : link.isRead
      ? read
      : unread;

  final String label;

  /// Null shows a dot.
  final IconData? icon;
}

/// The state of a link, with the day of the save below it. A [compact] one
/// is only the dot or the icon.
class _StateAndDate extends StatelessWidget {
  const _StateAndDate({
    required this.link,
    required this.state,
    required this.compact,
  });

  final Link link;
  final ReadingState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = tokensOf(context);
    final color = state == ReadingState.unread ? tokens.active : tokens.subtle;
    final mark = SizedBox.square(
      key: ValueKey('state-${state.name}'),
      dimension: 14,
      child: switch (state.icon) {
        null => Center(
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        final icon => Icon(icon, size: 14, color: color),
      },
    );
    if (compact) return Center(child: mark);
    final style = rowMetaStyle(ShadTheme.of(context)).copyWith(fontSize: 11);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            mark,
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                state.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(
                  color: color,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(shortDate(link.savedAt), maxLines: 1, style: style),
      ],
    );
  }
}
