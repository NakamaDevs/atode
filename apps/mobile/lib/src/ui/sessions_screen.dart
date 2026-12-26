import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import '../mobile_controller.dart';
import '../sessions.dart';
import 'atode_app.dart' show LinkRow, openLinkOrTell;
import 'parts.dart';

String _links(int count) => count == 1 ? '1 link' : '$count links';

/// Shows the list of the sessions as a page (GH126-AC1).
Future<void> showSessions(
  BuildContext context,
  MobileController controller,
  LinkLauncher openLink,
) => Navigator.of(context).push(
  ShadPageRoute<void>(
    builder: (_) => SessionsScreen(controller: controller, openLink: openLink),
  ),
);

/// Shows the links of the session [tag] (GH126-AC2).
Future<void> showSession(
  BuildContext context,
  MobileController controller,
  LinkLauncher openLink,
  String tag,
) => Navigator.of(context).push(
  ShadPageRoute<void>(
    builder: (_) =>
        SessionScreen(controller: controller, openLink: openLink, tag: tag),
  ),
);

/// The session of a link in the main list. A tap opens it (GH126-AC3).
class SessionLabel extends StatelessWidget {
  const SessionLabel({super.key, required this.tag, required this.onPressed});

  final String tag;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: 'Open session ${sessionNameOf(tag)}',
    onTap: onPressed,
    child: ExcludeSemantics(
      child: GestureDetector(
        key: const ValueKey('session-label'),
        // The space around the badge takes the tap too: a finger needs
        // more than the badge.
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: 48,
            minHeight: 48,
            // Room for the full name that the extension gives by default.
            maxWidth: 176,
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 8, right: 16),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: ShadBadge.outline(
                child: Text(
                  sessionNameOf(tag),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// [SessionsView] as a page of its own, with a "Back" button.
class SessionsScreen extends StatelessWidget {
  const SessionsScreen({
    super.key,
    required this.controller,
    required this.openLink,
  });

  final MobileController controller;
  final LinkLauncher openLink;

  @override
  Widget build(BuildContext context) => EdgeSwipeBack(
    child: AppScreen(
      title: 'Sessions',
      leading: IconAction(
        buttonKey: const ValueKey('sessions-back'),
        label: 'Back',
        icon: const Icon(LucideIcons.arrowLeft),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      body: SessionsView(
        controller: controller,
        onOpen: (tag) => showSession(context, controller, openLink, tag),
      ),
    ),
  );
}

/// The sessions of the local copy, newest first (GH126-AC1).
///
/// It has no title and no "Back" button, so a navigation can hold it as one
/// of its destinations (GH-133). It reads the sessions while it is in the
/// tree.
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
      final theme = ShadTheme.of(context);
      final rows = _sessions.rows;
      if (rows == null) return const SizedBox.shrink();
      if (rows.isEmpty) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No sessions yet. "Save all tabs" in the Atode extension saves '
              'the tabs of a window as a session.',
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      return ListView.builder(
        key: const ValueKey('sessions'),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final session = rows[i];
          void open() => widget.onOpen(session.tag);
          return SeparatedRow(
            first: i == 0,
            child: MergeSemantics(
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
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.name,
                          style: theme.textTheme.p.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_links(session.links)} · '
                          '${_time(session.savedAt)}',
                          style: mutedStyle(theme),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// The links of one session, and its actions (GH126-AC2).
class SessionScreen extends StatefulWidget {
  const SessionScreen({
    super.key,
    required this.controller,
    required this.openLink,
    required this.tag,
  });

  final MobileController controller;
  final LinkLauncher openLink;

  /// The session when the screen opens. A rename changes it.
  final String tag;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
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
    if (mounted) Navigator.of(context).pop();
  }

  String _openLabel(int count) => switch (_urls) {
    final urls? => 'Open next (${_next + 1} of ${urls.length})',
    null => 'Open all ($count)',
  };

  @override
  Widget build(BuildContext context) => EdgeSwipeBack(
    child: ListenableBuilder(
      listenable: _sessions,
      builder: (context, _) {
        final tag = _sessions.tag ?? widget.tag;
        final links = _sessions.window;
        final any = _sessions.ready && links.length > 0;
        return AppScreen(
          title: sessionNameOf(tag),
          leading: IconAction(
            buttonKey: const ValueKey('session-back'),
            label: 'Back',
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          body: !_sessions.ready
              ? const SizedBox.shrink()
              : !any
              ? const Center(child: Text('This session has no links.'))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ShadButton(
                            key: const ValueKey('session-open-all'),
                            onPressed: _openNext,
                            child: Text(_openLabel(links.length)),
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
                        ],
                      ),
                    ),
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
                        prototype: const RowPrototype(padding: LinkRow.padding),
                        itemBuilder: (context, i) => SeparatedRow(
                          first: i == 0,
                          child: switch (links[i]) {
                            final link? => LinkRow(
                              link: link,
                              openLink: widget.openLink,
                              trailing: link.isArchived
                                  ? const Padding(
                                      padding: EdgeInsets.only(right: 16),
                                      child: ShadBadge.secondary(
                                        child: Text('Archived'),
                                      ),
                                    )
                                  : null,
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
    ),
  );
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
