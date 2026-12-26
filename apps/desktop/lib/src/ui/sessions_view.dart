import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../desktop_controller.dart';
import '../navigation.dart';
import '../sessions.dart';
import 'atode_app.dart' show LinkTile;
import 'parts.dart';
import 'site_mark.dart' show tileRadius;

String _links(int count) => count == 1 ? '1 link' : '$count links';

/// The session of a link in the main list. A click opens it (GH126-AC3).
class SessionLabel extends StatelessWidget {
  const SessionLabel({
    super.key,
    required this.tag,
    required this.onPressed,
    this.more = 0,
  });

  final String tag;

  /// The number of other sessions that have the link.
  final int more;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    return Semantics(
      container: true,
      button: true,
      label: 'Open session ${sessionNameOf(tag)}',
      onTap: onPressed,
      child: ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: tokens.line)),
          ),
          child: ShadButton.link(
            key: const Key('session-label'),
            height: 20,
            gap: 5,
            padding: const EdgeInsets.only(left: 12),
            foregroundColor: tokens.subtle,
            hoverForegroundColor: tokens.active,
            textStyle: theme.textTheme.small.copyWith(fontSize: 12),
            leading: const Icon(LucideIcons.layers, size: 14),
            trailing: more > 0 ? Text('+$more') : null,
            onPressed: onPressed,
            child: Flexible(
              child: Text(
                sessionNameOf(tag),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text in the middle of an empty view.
class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

/// The sessions of the local copy, newest first (GH126-AC1).
///
/// It is one of the destinations of the navigation (GH-133). It reads the sessions while it is in the
/// tree.
class SessionsView extends StatefulWidget {
  const SessionsView({
    super.key,
    required this.controller,
    required this.onOpen,
  });

  final DesktopController controller;

  /// Opens the session with this tag.
  final void Function(String tag) onOpen;

  @override
  State<SessionsView> createState() => _SessionsViewState();
}

class _SessionsViewState extends State<SessionsView> {
  late final DesktopSessions _sessions = widget.controller.sessions;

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

  static String _day(DateTime time) =>
      time.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sessions,
    builder: (context, _) {
      final rows = _sessions.rows;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Headline(Destination.sessions.label, count: rows?.length),
          Expanded(
            child: switch (rows) {
              null => const SizedBox.shrink(),
              [] => const _Empty(
                'No sessions yet. "Save all tabs" in the Atode extension '
                'saves the tabs of a window as a session.',
              ),
              _ => ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) => _row(context, rows[index]),
              ),
            },
          ),
        ],
      );
    },
  );

  Widget _row(BuildContext context, SavedSession session) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.line)),
      ),
      child: ShadButton.ghost(
        key: const ValueKey('session-row'),
        height: AtodeNavigationTokens.row,
        padding: const EdgeInsets.symmetric(horizontal: pageInset),
        gap: 18,
        mainAxisAlignment: MainAxisAlignment.start,
        expands: true,
        hoverBackgroundColor: tokens.surface,
        decoration: const ShadDecoration(
          border: ShadBorder(radius: BorderRadius.zero),
        ),
        onPressed: () => widget.onOpen(session.tag),
        leading: const _Stack(),
        trailing: Icon(
          LucideIcons.chevronRight,
          size: 16,
          color: tokens.subtle,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              session.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.small.copyWith(
                fontSize: 15,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${_links(session.links)} · ${_day(session.savedAt)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mutedText(theme).copyWith(fontSize: 13),
            ),
          ],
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
      width: AtodeNavigationTokens.tile,
      height: AtodeNavigationTokens.tile,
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
    required this.openUrl,
    required this.tag,
    required this.backLabel,
    required this.onBack,
  });

  final DesktopController controller;
  final void Function(String url) openUrl;

  /// The session when the view opens. A rename changes it.
  final String tag;

  /// The name of the place that [onBack] shows.
  final String backLabel;
  final VoidCallback onBack;

  @override
  State<SessionView> createState() => _SessionViewState();
}

class _SessionViewState extends State<SessionView> {
  late final DesktopSessions _sessions = widget.controller.sessions;

  /// "Open all" asks first for more links than this.
  static const _openWithNoQuestion = 20;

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

  Future<bool> _ask(String title, String text, String action) async =>
      await showShadDialog<bool>(
        context: context,
        builder: (context) => ShadDialog.alert(
          title: Text(title),
          description: Text(text),
          actions: [
            ShadButton.outline(
              key: const Key('session-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ShadButton(
              key: const Key('session-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _openAll() async {
    final urls = await _sessions.urls();
    if (!mounted) return;
    if (urls.length > _openWithNoQuestion &&
        !await _ask(
          'Open ${_links(urls.length)}?',
          'Each link opens in its own browser tab.',
          'Open all',
        )) {
      return;
    }
    urls.forEach(widget.openUrl);
  }

  Future<void> _archiveAll() async {
    final count = await _sessions.liveLinks();
    if (!mounted) return;
    if (count == 0) {
      await showShadDialog<void>(
        context: context,
        builder: (context) => const ShadDialog.alert(
          title: Text('All links of this session are archived.'),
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

  /// Only for the height of a row.
  static final _prototypeLink = Link(
    url: 'https://a.example/',
    normalizedUrl: 'https://a.example/',
    title: 'A',
    savedAt: DateTime.utc(2026),
    source: LinkSource.manual,
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_sessions, widget.controller]),
    builder: (context, _) {
      final tag = _sessions.tag ?? widget.tag;
      final links = _sessions.window;
      final any = _sessions.ready && links.length > 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(pageInset - 12, 16, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ShadButton.ghost(
                key: const Key('session-back'),
                foregroundColor: tokensOf(context).active,
                hoverForegroundColor: tokensOf(context).active,
                onPressed: widget.onBack,
                leading: const Icon(LucideIcons.arrowLeft, size: 16),
                child: Text(widget.backLabel),
              ),
            ),
          ),
          Headline(
            sessionNameOf(tag),
            count: _sessions.ready ? links.length : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ShadButton(
                  key: const Key('session-open-all'),
                  enabled: any,
                  onPressed: _openAll,
                  child: Text(any ? 'Open all (${links.length})' : 'Open all'),
                ),
                ShadButton.outline(
                  key: const Key('session-archive-all'),
                  enabled: any,
                  onPressed: _archiveAll,
                  child: const Text('Archive all'),
                ),
                ShadButton.outline(
                  key: const Key('session-rename'),
                  enabled: any,
                  onPressed: () => _rename(tag),
                  child: const Text('Rename'),
                ),
                ShadButton.outline(
                  key: const Key('session-remove'),
                  enabled: any,
                  onPressed: () => _remove(tag),
                  child: const Text('Remove session'),
                ),
              ],
            ),
          ),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Expanded(
            child: any
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = LinkTile.isCompact(constraints.maxWidth);
                      return AnchoredList(
                        key: const Key('session-links'),
                        changes: _sessions,
                        move: () => links.move,
                        length: () => links.length,
                        onVisible: links.visible,
                        onScrolling: (value) => links.scrolling = value,
                        onSettled: () {},
                        prototype: LinkTile(
                          link: _prototypeLink,
                          synced: false,
                          selected: false,
                          compact: compact,
                          controller: widget.controller,
                        ),
                        itemBuilder: (context, index) => switch (links[index]) {
                          final link? => LinkTile(
                            key: const ValueKey('link-tile'),
                            link: link,
                            synced: !widget.controller.unsynced.contains(
                              link.normalizedUrl,
                            ),
                            selected: false,
                            compact: compact,
                            controller: widget.controller,
                            onActivate: () => widget.openUrl(link.url),
                          ),
                          // Its page loads.
                          null => const SizedBox.expand(),
                        },
                      );
                    },
                  )
                : _sessions.ready
                ? const _Empty('This session has no links.')
                : const SizedBox.shrink(),
          ),
        ],
      );
    },
  );
}

/// The new name of a session. A refused name keeps the dialog open.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.sessions, required this.name});

  final DesktopSessions sessions;
  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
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
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadDialog(
      title: const Text('Rename the session'),
      actions: [
        ShadButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ShadButton(
          key: const Key('save-session-name'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
      child: SizedBox(
        width: 480,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: 'Name',
                child: ShadInput(
                  key: const Key('session-name'),
                  controller: _name,
                  autofocus: true,
                  onSubmitted: (_) => _save(),
                ),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 6),
                Text(
                  error,
                  style: theme.textTheme.small.copyWith(
                    color: theme.colorScheme.destructive,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
