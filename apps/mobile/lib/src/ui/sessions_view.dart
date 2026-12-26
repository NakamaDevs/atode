import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/navigation_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import '../mobile_controller.dart';
import '../navigation.dart';
import '../sessions.dart';
import 'link_row.dart';
import 'parts.dart';
import 'site_mark.dart' show tileRadius;

String _links(int count) => count == 1 ? '1 link' : '$count links';

/// The session of a link in the main list. A tap opens it (GH126-AC3).
class SessionLabel extends StatelessWidget {
  const SessionLabel({
    super.key,
    required this.tag,
    required this.onPressed,
    this.more = 0,
    this.top = 0,
  });

  /// The smallest width and height that take the tap: a finger needs more
  /// than the text.
  static const target = 48.0;

  final String tag;

  /// The number of other sessions that have the link.
  final int more;

  /// The space above the text, which takes the tap too.
  final double top;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = rowMetaStyle(ShadTheme.of(context));
    return Semantics(
      container: true,
      button: true,
      label: 'Open session ${sessionNameOf(tag)}',
      onTap: onPressed,
      child: ExcludeSemantics(
        child: GestureDetector(
          key: const ValueKey('session-label'),
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: target,
              minHeight: target,
            ),
            child: Padding(
              padding: EdgeInsets.only(left: 8, top: top),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The icon is in the middle of the line of text.
                  Text.rich(
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(
                        LucideIcons.layers,
                        size: 12,
                        color: style.color,
                      ),
                    ),
                    style: style,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      more > 0
                          ? '${sessionNameOf(tag)} +$more'
                          : sessionNameOf(tag),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(
                        fontSize: 11,
                        height: 1.4 * 12 / 11,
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

/// The sessions of the local copy, newest first (GH126-AC1).
///
/// It is one of the destinations of the navigation (GH-133). It reads the
/// sessions while it is in the tree.
class SessionsView extends StatefulWidget {
  const SessionsView({
    super.key,
    required this.controller,
    required this.onOpen,
  });

  final MobileController controller;

  /// Opens the session with this tag.
  final void Function(String tag) onOpen;

  @override
  State<SessionsView> createState() => _SessionsViewState();
}

class _SessionsViewState extends State<SessionsView> {
  late final MobileSessions _sessions = widget.controller.sessions;

  @override
  void initState() {
    super.initState();
    _sessions.openList();
  }

  @override
  void dispose() {
    _sessions.closeList();
    super.dispose();
  }

  static String _time(DateTime time) =>
      time.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sessions,
    builder: (context, _) {
      final rows = _sessions.rows;
      return DestinationView(
        title: Destination.sessions.label,
        count: rows?.length,
        body: switch (rows) {
          null => const SizedBox.shrink(),
          [] => const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Text(
                'No sessions yet. "Save all tabs" in the Atode extension '
                'saves the tabs of a window as a session.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          _ => ListView.builder(
            key: const ValueKey('sessions'),
            primary: false,
            padding: EdgeInsets.zero,
            itemCount: rows.length,
            itemBuilder: (context, i) =>
                SeparatedRow(first: i == 0, child: _row(context, rows[i])),
          ),
        },
      );
    },
  );

  Widget _row(BuildContext context, SavedSession session) {
    final theme = ShadTheme.of(context);
    void open() => widget.onOpen(session.tag);
    return MergeSemantics(
      key: const ValueKey('session-row'),
      child: Semantics(
        button: true,
        onTap: open,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: pageInset,
              vertical: 18,
            ),
            child: Row(
              children: [
                const _Stack(),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.name,
                        style: rowTitleStyle(theme),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${_links(session.links)} · ${_time(session.savedAt)}',
                        style: rowMetaStyle(theme),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 13),
                Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: tokensOf(context).subtle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The marker of a session: two cards, one on the other.
class _Stack extends StatelessWidget {
  const _Stack();

  @override
  Widget build(BuildContext context) {
    final tokens = tokensOf(context);
    Widget card(Color color, {Widget? child}) => Container(
      width: AtodeNavigationTokens.compactTile,
      height: AtodeNavigationTokens.compactTile,
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: tokens.page),
        borderRadius: BorderRadius.circular(tileRadius),
      ),
      child: child,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: const Offset(-3, -3),
          child: Transform.rotate(angle: -0.21, child: card(tokens.line)),
        ),
        card(
          tokens.selected,
          child: Icon(
            LucideIcons.layers,
            size: AtodeNavigationTokens.icon,
            color: tokens.active,
          ),
        ),
      ],
    );
  }
}

/// The links of one session, and its actions (GH126-AC2).
class SessionView extends StatefulWidget {
  const SessionView({
    super.key,
    required this.controller,
    required this.openLink,
    required this.tag,
    required this.onBack,
    this.linkActions,
    this.browsers = const [],
    this.openRow,
  });

  final MobileController controller;
  final LinkLauncher openLink;

  /// The session when the view opens. A rename changes it.
  final String tag;

  /// Shows the place that opened the session.
  final VoidCallback onBack;

  /// The swipe actions of the rows, as in Saved links (GH136-AC9).
  final LinkActions? linkActions;
  final List<WebBrowser> browsers;
  final ValueNotifier<Object?>? openRow;

  @override
  State<SessionView> createState() => _SessionViewState();
}

class _SessionViewState extends State<SessionView> {
  late final MobileSessions _sessions = widget.controller.sessions;

  /// The links that "Open all" opens, from its first tap to its last link.
  /// A sync does not change them, so no link opens two times.
  List<String>? _urls;

  /// The place in [_urls] of the link that the next tap opens.
  var _next = 0;
  var _opening = false;

  @override
  void initState() {
    super.initState();
    _sessions.open(widget.tag);
  }

  @override
  void dispose() {
    _sessions.close();
    super.dispose();
  }

  /// Opens one link. The browser is then in front, and iOS can refuse an
  /// open from the background. So each link needs its own tap.
  Future<void> _openNext() async {
    if (_opening) return;
    _opening = true;
    try {
      final urls = _urls ?? await _sessions.urls();
      if (!mounted || urls.isEmpty) return;
      final result = await openLinkOrTell(
        context,
        urls[_next],
        widget.openLink,
      );
      if (!mounted) return;
      setState(() {
        // The person can try a link that failed again. A link that Atode
        // never opens must not stop the others.
        if (result != OpenLinkResult.failed) _next++;
        _urls = urls;
        if (_next == urls.length) {
          _urls = null;
          _next = 0;
        }
      });
    } finally {
      _opening = false;
    }
  }

  Future<bool> _ask(String title, String text, String action) async =>
      await showShadDialog<bool>(
        context: context,
        builder: (context) => ShadDialog.alert(
          title: Text(title),
          description: Text(text),
          actions: [
            ShadButton.outline(
              key: const ValueKey('session-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ShadButton(
              key: const ValueKey('session-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _archiveAll() async {
    final count = await _sessions.liveLinks();
    if (!mounted) return;
    if (count == 0) {
      await showShadDialog<void>(
        context: context,
        builder: (context) => ShadDialog.alert(
          title: const Text('All links of this session are archived.'),
          actions: [
            ShadButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    if (await _ask(
      'Archive ${_links(count)}?',
      'The links stay in this session and in "Archived".',
      'Archive all',
    )) {
      await _sessions.archiveAll();
    }
  }

  Future<void> _rename(String tag) => showShadDialog<void>(
    context: context,
    builder: (context) =>
        _RenameDialog(sessions: _sessions, name: sessionNameOf(tag)),
  );

  Future<void> _remove(String tag) async {
    if (!await _ask(
      'Remove the session "${sessionNameOf(tag)}"?',
      'The links stay in Atode. Only their session tag goes away.',
      'Remove session',
    )) {
      return;
    }
    await _sessions.remove();
    if (mounted) widget.onBack();
  }

  String _openLabel(int count) => switch (_urls) {
    final urls? => 'Open next (${_next + 1} of ${urls.length})',
    null => 'Open all ($count)',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sessions,
    builder: (context, _) {
      final tag = _sessions.tag ?? widget.tag;
      final links = _sessions.window;
      final any = _sessions.ready && links.length > 0;
      return DestinationView(
        title: sessionNameOf(tag),
        leading: IconAction(
          buttonKey: const ValueKey('session-back'),
          label: 'Back',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: widget.onBack,
        ),
        body: !_sessions.ready
            ? const SizedBox.shrink()
            : !any
            ? const Center(child: Text('This session has no links.'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _actions(context, tag, links.length),
                  const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  Expanded(
                    child: AnchoredList(
                      key: const ValueKey('session-links'),
                      changes: _sessions,
                      move: () => links.move,
                      length: () => links.length,
                      onVisible: links.visible,
                      onScrolling: (value) => links.scrolling = value,
                      onSettled: () {},
                      prototype: const LinkRowPrototype(),
                      itemBuilder: (context, i) => SeparatedRow(
                        first: i == 0,
                        child: switch (links[i]) {
                          final link? => LinkRow(
                            key: ValueKey(link.normalizedUrl),
                            link: link,
                            openLink: widget.openLink,
                            linkActions: widget.linkActions,
                            browsers: widget.browsers,
                            openRow: widget.openRow,
                          ),
                          // Its page loads.
                          null => const SizedBox.expand(),
                        },
                      ),
                    ),
                  ),
                ],
              ),
      );
    },
  );

  Widget _actions(BuildContext context, String tag, int count) {
    final buttons = [
      ShadButton(
        key: const ValueKey('session-open-all'),
        onPressed: _openNext,
        child: Text(_openLabel(count)),
      ),
      ShadButton.outline(
        key: const ValueKey('session-archive-all'),
        onPressed: _archiveAll,
        child: const Text('Archive all'),
      ),
      ShadButton.outline(
        key: const ValueKey('session-rename'),
        onPressed: () => _rename(tag),
        child: const Text('Rename'),
      ),
      ShadButton.outline(
        key: const ValueKey('session-remove'),
        onPressed: () => _remove(tag),
        child: const Text('Remove session'),
      ),
    ];
    // On a low screen, or with large text, the buttons are in one line that
    // scrolls. So the links keep their room (GH136-AC7).
    if (isLow(context) || RowSizes(context).compact) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, 12),
        child: Row(spacing: 8, children: buttons),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, 12),
      child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
    );
  }
}

/// The new name of a session. A refused name keeps the dialog open.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.sessions, required this.name});

  final MobileSessions sessions;
  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name);
  final _focus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = await widget.sessions.rename(_name.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => ShadDialog(
    title: const Text('Rename the session'),
    actions: [
      ShadButton.outline(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      ShadButton(
        key: const ValueKey('save-session-name'),
        onPressed: _save,
        child: const Text('Save'),
      ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Field(
            label: 'Name',
            focusNode: _focus,
            child: ShadInput(
              key: const ValueKey('session-name'),
              controller: _name,
              focusNode: _focus,
              autofocus: true,
              onSubmitted: (_) => _save(),
            ),
          ),
          if (_error case final error?) ErrorLine(error),
        ],
      ),
    ),
  );
}
