import 'dart:async';

import 'package:atode_backup/atode_backup.dart' show RestoreGroup;
import 'package:atode_client/atode_client.dart' show accountDeletionPage;
import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../backup.dart';
import '../desktop_controller.dart';
import '../mcp_control.dart';
import '../navigation.dart';
import 'home_screen.dart';
import 'parts.dart';
import 'reader_view.dart';
import 'search_filters.dart';
import 'sessions_view.dart';
import 'site_mark.dart';

/// The Atode desktop app: sign-in, the link list with details, save, and
/// settings. It draws with shad and the Atode themes, and it follows the
/// brightness of the system (GH60-AC7).
class AtodeDesktopApp extends StatelessWidget {
  const AtodeDesktopApp({
    super.key,
    required this.controller,
    required this.openUrl,
  });

  final DesktopController controller;

  /// Opens a link in the browser of the person.
  final void Function(String url) openUrl;

  @override
  Widget build(BuildContext context) => ShadApp(
    title: 'Atode',
    theme: atodeLightTheme,
    darkTheme: atodeDarkTheme,
    themeMode: ShadThemeMode.system,
    // shad gives plain text no font. This makes Inter the font of each
    // text that names no style (GH60-AC4).
    builder: (context, child) {
      final theme = ShadTheme.of(context);
      return DefaultTextStyle(
        style: theme.textTheme.muted.copyWith(
          color: theme.colorScheme.foreground,
        ),
        child: child!,
      );
    },
    home: _FocusWatcher(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => switch (controller.signedIn) {
          null => const Center(
            child: SizedBox.square(dimension: 24, child: ShadSpinner()),
          ),
          false => SignInScreen(controller: controller),
          true => HomeScreen(controller: controller, openUrl: openUrl),
        },
      ),
    ),
  );
}

/// Tells the controller when the window gets focus (GH30-AC11).
class _FocusWatcher extends StatefulWidget {
  const _FocusWatcher({required this.controller, required this.child});

  final DesktopController controller;
  final Widget child;

  @override
  State<_FocusWatcher> createState() => _FocusWatcherState();
}

class _FocusWatcherState extends State<_FocusWatcher> {
  late final AppLifecycleListener _listener = AppLifecycleListener(
    onResume: widget.controller.focused,
  );

  @override
  void initState() {
    super.initState();
    _listener;
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A text field with its name above it.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: ShadTheme.of(context).textTheme.small),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// Text that the person can select with the mouse and copy.
class _Selectable extends StatefulWidget {
  const _Selectable(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  State<_Selectable> createState() => _SelectableState();
}

class _SelectableState extends State<_Selectable> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectableRegion(
    focusNode: _focus,
    selectionControls: emptyTextSelectionControls,
    child: Text(widget.text, style: widget.style),
  );
}

/// The first screen of a fresh install (GH30-AC4).
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.controller});

  final DesktopController controller;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late final _server = TextEditingController(text: widget.controller.serverUrl);
  final _token = TextEditingController();
  var _withToken = false;

  @override
  void dispose() {
    _server.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = ShadTheme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Atode', style: theme.textTheme.h2),
              const SizedBox(height: 8),
              Text(
                'Sign in to read and save your links on this computer.',
                style: mutedText(theme),
              ),
              const SizedBox(height: 24),
              _Field(
                label: 'Server',
                child: ShadInput(key: const Key('server'), controller: _server),
              ),
              const SizedBox(height: 16),
              if (!_withToken) ...[
                ShadButton(
                  enabled: !controller.busy,
                  onPressed: () => controller.signInWithBrowser(_server.text),
                  child: const Text('Sign in'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your browser opens the sign-in page of the server.',
                  style: mutedText(theme),
                ),
                const SizedBox(height: 8),
                ShadButton.ghost(
                  onPressed: () => setState(() => _withToken = true),
                  child: const Text('Use a token instead'),
                ),
              ] else ...[
                _Field(
                  label: 'Token from the web app',
                  child: ShadInput(
                    key: const Key('token'),
                    controller: _token,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                  ),
                ),
                const SizedBox(height: 16),
                ShadButton(
                  enabled: !controller.busy,
                  onPressed: () =>
                      controller.signInWithToken(_token.text, _server.text),
                  child: const Text('Sign in with the token'),
                ),
                const SizedBox(height: 8),
                ShadButton.ghost(
                  onPressed: () => setState(() => _withToken = false),
                  child: const Text('Sign in in the browser'),
                ),
              ],
              if (controller.busy) ...[
                const SizedBox(height: 16),
                const ShadProgress(),
              ],
              if (controller.message case final message?) ...[
                const SizedBox(height: 16),
                Text(
                  message,
                  style: DefaultTextStyle.of(context).style
                      .copyWith(color: theme.colorScheme.destructive),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Saved links": the link list, the search field, and the details pane
/// (GH30-AC10).
class LinksScreen extends StatefulWidget {
  const LinksScreen({
    super.key,
    required this.controller,
    required this.openUrl,
    required this.onSession,
  });

  final DesktopController controller;
  final void Function(String url) openUrl;

  /// Opens the session with this tag (GH126-AC3).
  final void Function(String tag) onSession;

  @override
  State<LinksScreen> createState() => _LinksScreenState();
}

class _LinksScreenState extends State<LinksScreen> {
  late final _search = TextEditingController(text: widget.controller.query);

  /// Whether the filter panel is open (GH-97).
  var _filtersOpen = false;

  /// The focus of the list, for its keys (GH73-AC10). The search field is
  /// not in it, so a key there types in the field (GH73-AC11).
  final _listFocus = FocusNode(debugLabel: 'link list');

  /// Whether the reader closes in this frame, so the row of the selected link
  /// takes the focus (GH151-AC2).
  var _returning = false;

  void _closeReader() {
    _returning = true;
    controller.closeReader();
    // This runs before the callback of the row. So the list keeps the focus
    // only when the row is far from the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _returning = false;
      if (mounted) _listFocus.requestFocus();
    });
  }

  /// Moves the selection with a key. The list takes the focus, so no focus
  /// ring stays on the old row.
  void _move(VoidCallback select) {
    _listFocus.requestFocus();
    select();
  }

  @override
  void dispose() {
    _search.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  DesktopController get controller => widget.controller;

  /// Asks before the archived links of [keys] go, then deletes them
  /// (GH69-AC9).
  Future<void> _askDelete(List<String> keys) async {
    if (keys.isEmpty) return;
    final count = keys.length;
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (context) => ShadDialog.alert(
        title: Text(
          count == 1
              ? 'Delete 1 archived link?'
              : 'Delete $count archived links?',
        ),
        description: const Text('This cannot be undone.'),
        actions: [
          ShadButton.outline(
            key: const Key('cancel-delete'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ShadButton.destructive(
            key: const Key('confirm-delete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.deleteArchived(keys);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    final selected = controller.selectedLink;
    final box = ShadBorder.all(
      color: tokens.line,
      width: 1,
      radius: BorderRadius.circular(tileRadius),
    );
    return Column(
      children: [
        // The open reader has its own title.
        if (controller.reader == null)
          Headline(
            Destination.links.label,
            count: controller.hasMore ? null : controller.window.length,
          )
        else
          const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: pageInset),
          child: Row(
            children: [
              Expanded(
                child: ShadInput(
                  key: const Key('search'),
                  controller: _search,
                  onChanged: controller.setQuery,
                  constraints: const BoxConstraints(
                    minHeight: AtodeNavigationTokens.tab,
                  ),
                  decoration: ShadDecoration(
                    color: tokens.surface,
                    border: box,
                  ),
                  leading: Icon(
                    LucideIcons.search,
                    size: AtodeNavigationTokens.icon,
                    color: tokens.subtle,
                  ),
                  placeholder: const Text(
                    'Search titles, URLs, notes, highlights, and articles',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ShadButton.outline(
                key: const Key('search-filters'),
                height: AtodeNavigationTokens.tab,
                decoration: ShadDecoration(border: box),
                onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                leading: const Icon(
                  LucideIcons.listFilter,
                  size: AtodeNavigationTokens.icon,
                ),
                child: Text(
                  controller.search.hasFilters ? 'Filters (on)' : 'Filters',
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: pageInset,
            vertical: 12,
          ),
          child: Row(
            children: [
              ShadTabs<LinkFilter>(
                value: controller.filter,
                onChanged: controller.setFilter,
                padding: EdgeInsets.zero,
                decoration: const ShadDecoration(color: Color(0x00000000)),
                tabs: [
                  for (final (filter, label) in const [
                    (LinkFilter.unread, 'Unread'),
                    (LinkFilter.read, 'Read'),
                    (LinkFilter.archived, 'Archived'),
                  ])
                    ShadTab(
                      value: filter,
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      foregroundColor: tokens.subtle,
                      selectedForegroundColor: tokens.active,
                      selectedBackgroundColor: tokens.selected,
                      selectedHoverBackgroundColor: tokens.selected,
                      child: Text(label),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Newest first',
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: mutedText(theme).copyWith(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        if (_filtersOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, 12),
            child: SearchFilters(controller: controller),
          ),
        if (controller.searchNote case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                note,
                key: const Key('search-note'),
                style: mutedText(theme),
              ),
            ),
          ),
        const ShadSeparator.horizontal(margin: EdgeInsets.zero),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The list keeps its place below the reader (GH151-AC2).
              Kept(
                shown: controller.reader == null,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 3,
                      child: CallbackShortcuts(
                        bindings: {
                          const SingleActivator(
                            LogicalKeyboardKey.arrowDown,
                          ): () =>
                              _move(controller.selectNext),
                          const SingleActivator(LogicalKeyboardKey.keyJ): () =>
                              _move(controller.selectNext),
                          const SingleActivator(
                            LogicalKeyboardKey.arrowUp,
                          ): () =>
                              _move(controller.selectPrevious),
                          const SingleActivator(LogicalKeyboardKey.keyK): () =>
                              _move(controller.selectPrevious),
                          const SingleActivator(LogicalKeyboardKey.enter):
                              controller.openReader,
                        },
                        child: Focus(
                          focusNode: _listFocus,
                          child: LayoutBuilder(
                            builder: (context, constraints) => _list(
                              context,
                              compact: LinkTile.isCompact(constraints.maxWidth),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (selected != null) ...[
                      const ShadSeparator.vertical(margin: EdgeInsets.zero),
                      Expanded(
                        flex: 2,
                        child: LinkDetails(
                          link: selected,
                          synced: !controller.unsynced.contains(
                            selected.normalizedUrl,
                          ),
                          controller: controller,
                          openUrl: widget.openUrl,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (controller.reader case final content?)
                ReaderView(
                  controller: controller,
                  content: content,
                  onClose: _closeReader,
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Only for the height of a row.
  static final _prototypeLink = Link(
    url: 'https://a.example/',
    normalizedUrl: 'https://a.example/',
    title: 'A',
    savedAt: DateTime.utc(2026),
    source: LinkSource.manual,
  );

  Widget _list(BuildContext context, {required bool compact}) {
    final links = controller.window;
    if (links.length == 0) {
      return Center(
        child: Text(switch ((
          !controller.search.usesServer,
          controller.filter,
        )) {
          (false, _) => 'No links match the search.',
          (true, LinkFilter.unread) => 'No unread links.',
          (true, LinkFilter.read) => 'No read links.',
          (true, LinkFilter.archived) => 'No archived links.',
        }, style: mutedText(ShadTheme.of(context))),
      );
    }
    final list = AnchoredList(
      key: const Key('links'),
      changes: controller,
      move: () => links.move,
      length: () => links.length,
      extraRows: controller.hasMore ? 1 : 0,
      onVisible: links.visible,
      onScrolling: (value) => links.scrolling = value,
      onSettled: controller.keepPlace,
      prototype: LinkTile(
        link: _prototypeLink,
        synced: false,
        selected: false,
        compact: compact,
        controller: controller,
        onDelete: () {},
      ),
      itemBuilder: (context, index) {
        if (index == links.length) {
          return Center(
            child: ShadButton.ghost(
              key: const Key('show-more'),
              onPressed: controller.showMore,
              child: const Text('Show more'),
            ),
          );
        }
        final link = links[index];
        // Its page loads.
        if (link == null) return const SizedBox.expand();
        return LinkTile(
          key: const ValueKey('link-tile'),
          link: link,
          synced: !controller.unsynced.contains(link.normalizedUrl),
          selected: link.normalizedUrl == controller.selected,
          compact: compact,
          controller: controller,
          onDelete: () => _askDelete([link.normalizedUrl]),
          takesFocus: _returning && link.normalizedUrl == controller.selected,
          onSelected: _listFocus.requestFocus,
          onSession: widget.onSession,
        );
      },
    );
    if (controller.filter != LinkFilter.archived) return list;
    // Only the shown links count: a search can hide a checked link.
    final shownChecked = controller.shownChecked;
    final checked = shownChecked.length;
    final allChecked = checked == links.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(pageInset, 8, 12, 8),
          child: Row(
            children: [
              ShadCheckbox(
                key: const Key('select-all'),
                value: allChecked,
                onChanged: (_) => controller.checkAll(),
                label: const Text('Select all'),
              ),
              const Spacer(),
              ShadButton.destructive(
                key: const Key('delete-selected'),
                size: ShadButtonSize.sm,
                enabled: checked > 0,
                onPressed: () => _askDelete(shownChecked),
                child: Text('Delete selected ($checked)'),
              ),
            ],
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}

/// One row of the list, with the read and archive buttons. A click, or
/// Enter or Space on the focused row, selects the link.
class LinkTile extends StatefulWidget {
  const LinkTile({
    super.key,
    required this.link,
    required this.synced,
    required this.selected,
    required this.controller,
    this.compact = false,
    this.takesFocus = false,
    this.onDelete,
    this.onSelected,
    this.onActivate,
    this.onSession,
  });

  final Link link;
  final bool synced;
  final bool selected;

  /// Whether the row hides the text of the state and the date.
  final bool compact;

  /// Whether the row asks for the focus now (GH151-AC2).
  final bool takesFocus;

  /// Whether a list with [width] shows compact rows.
  static bool isCompact(double width) => width < 560;

  final DesktopController controller;

  /// Called after a click selects the link, so the list takes the focus
  /// for its keys (GH73-AC10).
  final VoidCallback? onSelected;

  /// Asks to delete the link. An archived link only shows it (GH69-AC9).
  /// With null, an archived link has a label in place of its check box.
  final VoidCallback? onDelete;

  /// Runs on a click in place of the selection (GH126-AC2).
  final VoidCallback? onActivate;

  /// Opens the session of the link. With null, the row does not name it
  /// (GH126-AC3).
  final void Function(String tag)? onSession;

  @override
  State<LinkTile> createState() => _LinkTileState();
}

class _LinkTileState extends State<LinkTile> {
  final _focus = FocusNode(debugLabel: 'link row');
  var _hovered = false;
  var _focused = false;

  @override
  void didUpdateWidget(LinkTile old) {
    super.didUpdateWidget(old);
    if (!widget.takesFocus || old.takesFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      // Nothing moves when the full row shows.
      for (final edge in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(context, alignmentPolicy: edge);
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _select() => switch (widget.onActivate) {
    null => widget.controller.select(widget.link),
    final activate => activate(),
  };

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    final link = widget.link;
    final controller = widget.controller;
    final host = Uri.tryParse(link.url)?.host ?? '';
    return FocusableActionDetector(
      focusNode: _focus,
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (value) => setState(() => _hovered = value),
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _select();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _select();
          widget.onSelected?.call();
        },
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AtodeNavigationTokens.row,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? tokens.selected
                : _hovered
                ? tokens.surface
                : null,
            border: Border(bottom: BorderSide(color: tokens.line)),
          ),
          foregroundDecoration: _focused
              ? BoxDecoration(
                  border: Border.all(color: tokens.active, width: 2),
                )
              : null,
          padding: const EdgeInsets.fromLTRB(pageInset, 8, 12, 8),
          child: Row(
            children: [
              if (link.isArchived && widget.onDelete != null) ...[
                Semantics(
                  label: 'Select ${link.title.isEmpty ? link.url : link.title}',
                  child: ShadCheckbox(
                    key: const Key('check'),
                    value: controller.checked.contains(link.normalizedUrl),
                    onChanged: (_) => controller.toggleChecked(link),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              SiteMark(host),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      link.title.isEmpty ? link.url : link.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.small.copyWith(
                        fontSize: 15,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.foreground,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: mutedText(theme).copyWith(fontSize: 13),
                          ),
                        ),
                        if ((sessionTagOf(link), widget.onSession) case (
                          final tag?,
                          final open?,
                        ))
                          Flexible(
                            child: SessionLabel(
                              tag: tag,
                              more: link.tags.where(isSessionTag).length - 1,
                              onPressed: () => open(tag),
                            ),
                          ),
                        if (!widget.synced) ...[
                          const SizedBox(width: 8),
                          const _NotSynced(),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _ReadingState(link: link, compact: widget.compact),
              if (!widget.compact)
                SizedBox(
                  width: 56,
                  child: Text(
                    _shortDate(link.savedAt),
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    style: mutedText(theme).copyWith(fontSize: 13),
                  ),
                ),
              const SizedBox(width: 8),
              if (!link.isArchived)
                link.isRead
                    ? IconAction(
                        buttonKey: const Key('mark-unread'),
                        label: 'Mark as unread',
                        icon: const Icon(LucideIcons.mail),
                        onPressed: () => controller.setRead(link, false),
                      )
                    : IconAction(
                        buttonKey: const Key('mark-read'),
                        label: 'Mark as read',
                        icon: const Icon(LucideIcons.check),
                        onPressed: () => controller.setRead(link, true),
                      ),
              if (!link.isArchived)
                IconAction(
                  buttonKey: const Key('archive'),
                  label: 'Archive',
                  icon: const Icon(LucideIcons.archive),
                  onPressed: () => controller.archive(link),
                ),
              // The columns stay in line with the rows that have two buttons.
              if (link.isArchived && widget.onDelete == null)
                const SizedBox(width: 72),
              if (link.isArchived && widget.onDelete != null)
                IconAction(
                  buttonKey: const Key('delete'),
                  label: 'Delete',
                  icon: const Icon(LucideIcons.trash2),
                  onPressed: widget.onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The day of [time] on this computer, such as "Dec 24".
String _shortDate(DateTime time) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final day = time.toLocal();
  return '${months[day.month - 1]} ${day.day}';
}

/// Whether the link is unread, read, or archived. A [compact] row shows only
/// the dot or the icon.
class _ReadingState extends StatelessWidget {
  const _ReadingState({required this.link, required this.compact});

  final Link link;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = tokensOf(context);
    final (name, icon) = link.isArchived
        ? ('Archived', LucideIcons.archive)
        : link.isRead
        ? ('Read', LucideIcons.check)
        : ('Unread', null);
    final color = icon == null ? tokens.active : tokens.subtle;
    final mark = SizedBox.square(
      key: Key('state-${name.toLowerCase()}'),
      dimension: 14,
      child: icon == null
          ? Center(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            )
          : Icon(icon, size: 14, color: color),
    );
    if (compact) return Semantics(label: name, child: mark);
    return SizedBox(
      width: 80,
      child: Row(
        children: [
          mark,
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ShadTheme.of(context).textTheme.small
                  .copyWith(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotSynced extends StatelessWidget {
  const _NotSynced();

  @override
  Widget build(BuildContext context) =>
      const ShadBadge.secondary(child: Text('Not synced'));
}

/// The details pane of one link.
class LinkDetails extends StatelessWidget {
  const LinkDetails({
    super.key,
    required this.link,
    required this.synced,
    required this.controller,
    required this.openUrl,
  });

  final Link link;
  final bool synced;
  final DesktopController controller;
  final void Function(String url) openUrl;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final facts = mutedText(theme);
    String day(DateTime time) => time
        .toLocal()
        .toIso8601String()
        .substring(0, 16)
        .replaceFirst('T', ' ');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Selectable(
          link.title.isEmpty ? link.url : link.title,
          style: theme.textTheme.h4,
        ),
        const SizedBox(height: 8),
        _Selectable(link.url, style: theme.textTheme.small),
        const SizedBox(height: 16),
        Text('Saved ${day(link.savedAt)}', style: facts),
        if (link.readAt case final readAt?)
          Text('Read ${day(readAt)}', style: facts),
        if (link.archivedAt case final archivedAt?)
          Text('Archived ${day(archivedAt)}', style: facts),
        if (link.tags.isNotEmpty)
          Text('Tags: ${link.tags.join(', ')}', style: facts),
        Text(synced ? 'Synced' : 'Not synced', style: facts),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ShadButton(
              key: const Key('details-reader'),
              onPressed: controller.openReader,
              leading: const Icon(LucideIcons.bookOpen),
              child: const Text('Read'),
            ),
            ShadButton.outline(
              onPressed: () => openUrl(link.url),
              leading: const Icon(LucideIcons.externalLink),
              child: const Text('Open'),
            ),
            if (link.isRead)
              ShadButton.outline(
                key: const Key('details-unread'),
                onPressed: () => controller.setRead(link, false),
                child: const Text('Mark as unread'),
              )
            else
              ShadButton.outline(
                key: const Key('details-read'),
                onPressed: () => controller.setRead(link, true),
                child: const Text('Mark as read'),
              ),
            if (!link.isArchived)
              ShadButton.outline(
                key: const Key('details-archive'),
                onPressed: () => controller.archive(link),
                child: const Text('Archive'),
              ),
          ],
        ),
      ],
    );
  }
}

/// The result of the last sync, and the number of changes that wait.
class StatusLine extends StatelessWidget {
  const StatusLine({super.key, required this.controller, this.message});

  final DesktopController controller;

  /// The error to show in place of the sync result.
  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final text = message ?? controller.syncStatus;
    final waiting = controller.unsynced.length;
    return ColoredBox(
      color: theme.colorScheme.muted,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              waiting == 0 ? controller.serverUrl : '$waiting not synced',
              style: mutedText(theme),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saves a link from the clipboard or a typed URL (GH30-AC8, GH30-AC9).
class SaveDialog extends StatefulWidget {
  const SaveDialog({
    super.key,
    required this.controller,
    required this.initialUrl,
  });

  final DesktopController controller;
  final String initialUrl;

  @override
  State<SaveDialog> createState() => _SaveDialogState();
}

class _SaveDialogState extends State<SaveDialog> {
  late final _url = TextEditingController(text: widget.initialUrl);
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = await widget.controller.save(_url.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => ShadDialog(
    title: const Text('Save a link'),
    actions: [
      ShadButton.ghost(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      ShadButton(onPressed: _save, child: const Text('Save')),
    ],
    child: SizedBox(
      width: 480,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Field(
              label: 'URL',
              child: ShadInput(
                key: const Key('url'),
                controller: _url,
                autofocus: true,
                onSubmitted: (_) => _save(),
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 6),
              Text(
                error,
                style: ShadTheme.of(context).textTheme.small.copyWith(
                  color: ShadTheme.of(context).colorScheme.destructive,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// "Settings": the navigation, the account, the server, and the local MCP
/// server (GH30-AC13).
class SettingsView extends StatefulWidget {
  const SettingsView({
    super.key,
    required this.controller,
    required this.openUrl,
  });

  /// Opens a web page in the browser: here the account deletion page of
  /// the server.
  final void Function(String url) openUrl;

  final DesktopController controller;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  DesktopController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.checkMcp();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final status = controller.mcpStatus;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Headline(Destination.settings.label),
          Container(
            constraints: const BoxConstraints(
              maxWidth: AtodeNavigationTokens.content,
            ),
            padding: const EdgeInsets.fromLTRB(
              pageInset,
              0,
              pageInset,
              pageInset,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                _Section(
                  title: 'Navigation',
                  icon: LucideIcons.slidersHorizontal,
                  children: [
                    Text(
                      'Choose the layout for wide windows on this computer. '
                      'A window with no room for the sidebar shows the tabs.',
                      style: mutedText(theme),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (layout, icon) in const [
                          (WideLayout.tabs, LucideIcons.panelTop),
                          (WideLayout.sidebar, LucideIcons.panelLeft),
                        ])
                          _layoutButton(layout, icon),
                      ],
                    ),
                  ],
                ),
                _Section(
                  title: 'Account',
                  icon: LucideIcons.key,
                  children: [
                    Text('Server', style: theme.textTheme.small),
                    const SizedBox(height: 4),
                    Text(controller.serverUrl, style: mutedText(theme)),
                    const SizedBox(height: 12),
                    ShadButton.outline(
                      // The server can be slow to end the session, and the
                      // app does not wait for it.
                      onPressed: () => unawaited(controller.signOut()),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
                _Section(
                  title: 'Local MCP server',
                  icon: LucideIcons.monitor,
                  children: [
                    ShadSwitch(
                      key: const Key('mcp-switch'),
                      value: controller.mcpEnabled,
                      onChanged: controller.setMcpEnabled,
                      label: const Text(
                        'Let assistants on this computer use Atode',
                      ),
                      sublabel: const Text(
                        'When this is off, "atode mcp serve" does not start.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Add the server to Claude Code with this line:'),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: _Selectable(
                            controller.mcp.setupLine,
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                        ),
                        IconAction(
                          buttonKey: const Key('copy-setup-line'),
                          label: 'Copy the set-up line',
                          icon: const Icon(LucideIcons.copy),
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: controller.mcp.setupLine),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(switch (status) {
                      null => 'Checking the MCP server.',
                      McpStatus(available: false, :final message) =>
                        message ?? 'The MCP server is not in this build.',
                      McpStatus(
                        signedIn: true,
                        :final serverUrl,
                        :final message,
                      ) =>
                        'The MCP server is signed in on '
                            '${serverUrl ?? 'its server'}.'
                            '${message == null ? '' : ' $message'}',
                      McpStatus() => 'The MCP server is not signed in.',
                    }),
                    if (status != null &&
                        status.available &&
                        !status.signedIn) ...[
                      const SizedBox(height: 8),
                      ShadButton(
                        enabled: !controller.busy,
                        onPressed: controller.signInMcp,
                        child: const Text('Sign in the MCP server'),
                      ),
                    ],
                  ],
                ),
                if (controller.backup case final backup?)
                  _BackupSection(controller: controller, backup: backup),
                if (controller.message case final message?)
                  Text(
                    message,
                    style: DefaultTextStyle.of(context).style
                        .copyWith(color: theme.colorScheme.destructive),
                  ),
                _Section(
                  title: 'Delete account',
                  icon: LucideIcons.trash2,
                  children: [
                    Text(
                      'Delete account deletes the account and all its data on '
                      'this server. The page opens in the browser. It offers '
                      'a backup first, and asks you to confirm.',
                      style: mutedText(theme),
                    ),
                    const SizedBox(height: 8),
                    ShadButton.destructive(
                      key: const Key('delete-account'),
                      onPressed: () => widget.openUrl(
                        '${accountDeletionPage(controller.serverUrl)}',
                      ),
                      child: const Text('Delete account…'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _layoutButton(WideLayout layout, IconData icon) {
    final tokens = tokensOf(context);
    final selected = controller.wideLayout == layout;
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: ShadButton.outline(
          key: Key('layout-${layout.name}'),
          backgroundColor: selected ? tokens.selected : null,
          hoverBackgroundColor: selected ? tokens.selected : null,
          foregroundColor: selected ? tokens.active : null,
          hoverForegroundColor: selected ? tokens.active : null,
          leading: Icon(icon, size: AtodeNavigationTokens.icon),
          onPressed: () => controller.setWideLayout(layout),
          child: Text(layout.label),
        ),
      ),
    );
  }
}

/// One part of Settings: a card with an icon and a title.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = tokensOf(context);
    return ShadCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      radius: BorderRadius.circular(AtodeNavigationTokens.tabRadius),
      border: ShadBorder.all(color: tokens.line, width: 1),
      backgroundColor: tokens.page,
      shadows: const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: AtodeNavigationTokens.icon,
                color: tokens.subtle,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: theme.textTheme.large)),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

/// The scheduled backup to iCloud Drive or a chosen folder (GH71-AC9,
/// GH-71 step 1b).
class _BackupSection extends StatelessWidget {
  const _BackupSection({required this.controller, required this.backup});

  final DesktopController controller;
  final DesktopBackup backup;

  static String _time(DateTime time) =>
      time.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final status = backup.status;
    final place = backup.place;
    final good = status.lastGoodAt;
    final last = switch ((status.lastAt, status.lastError)) {
      (null, _) => 'No backup yet.',
      (final at?, null) => 'Last backup: ${_time(at)}, good.',
      (final at?, final error?) =>
        'Last backup: ${_time(at)}, failed: $error'
            '${good == null ? '' : ' Last good backup: ${_time(good)}.'}',
    };
    return _Section(
      title: 'Backup',
      icon: LucideIcons.cloudUpload,
      children: [
        ShadSwitch(
          key: const Key('backup-switch'),
          value: status.enabled,
          onChanged: controller.setBackupEnabled,
          label: const Text('Back up all links on a schedule'),
          sublabel: const Text(
            'Each backup is a folder with links.json and manifest.json. '
            'The newest 7 stay.',
          ),
        ),
        const SizedBox(height: 12),
        ShadRadioGroup<BackupInterval>(
          key: ValueKey(status.interval),
          initialValue: status.interval,
          enabled: status.enabled,
          onChanged: (value) {
            if (value != null) controller.setBackupInterval(value);
          },
          items: [
            for (final interval in BackupInterval.values)
              ShadRadio(value: interval, label: Text(interval.label)),
          ],
        ),
        const SizedBox(height: 12),
        Text('Place', style: theme.textTheme.small),
        const SizedBox(height: 4),
        if (place != null)
          _Selectable(place.path, style: mutedText(theme))
        else
          Text('iCloud Drive is off on this Mac.', style: mutedText(theme)),
        const SizedBox(height: 8),
        // GH-71 step 1b: any folder, such as one that Google Drive for
        // desktop or iCloud Drive syncs.
        Wrap(
          spacing: 8,
          children: [
            ShadButton.outline(
              key: const Key('backup-choose-folder'),
              onPressed: controller.chooseBackupPlace,
              child: const Text('Choose folder…'),
            ),
            if (status.folder != null)
              ShadButton.outline(
                key: const Key('backup-use-icloud'),
                onPressed: controller.useIcloudDriveForBackup,
                child: const Text('Use iCloud Drive'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          last,
          style: status.lastError == null
              ? null
              : DefaultTextStyle.of(context).style
                    .copyWith(color: theme.colorScheme.destructive),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ShadButton.outline(
              key: const Key('backup-now'),
              enabled: !backup.running,
              onPressed: controller.backupNow,
              child: Text(backup.running ? 'Backing up' : 'Back up now'),
            ),
            ShadButton.outline(
              key: const Key('restore-open'),
              onPressed: controller.restore == null
                  ? controller.openRestore
                  : controller.closeRestore,
              child: Text(controller.restore == null ? 'Restore…' : 'Close'),
            ),
          ],
        ),
        if (controller.restore case final view?) ...[
          const SizedBox(height: 16),
          _RestoreSection(controller: controller, view: view),
        ],
      ],
    );
  }
}

/// The restore view (GH72-AC11, GH72-AC12): the backups, the plan, and
/// the result.
class _RestoreSection extends StatelessWidget {
  const _RestoreSection({required this.controller, required this.view});

  final DesktopController controller;
  final RestoreView view;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final plan = view.plan;
    final writes = plan?.writes.length ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Restore', style: theme.textTheme.large),
        const SizedBox(height: 4),
        Text(
          'A restore adds the links of a backup to the account. It never '
          'deletes a link and never makes a second copy of one.',
          style: mutedText(theme),
        ),
        const SizedBox(height: 12),
        if (view.backups.isEmpty)
          Text('No backup in the backup place.', style: mutedText(theme)),
        for (final backup in view.backups)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ShadButton.ghost(
              key: Key('restore-backup-${backup.name}'),
              enabled: !view.working,
              onPressed: () => controller.chooseBackup(backup.path),
              child: Text(
                '${_BackupSection._time(backup.createdAt)} · '
                '${backup.device} · ${backup.linkCount} '
                '${backup.linkCount == 1 ? 'link' : 'links'}',
              ),
            ),
          ),
        const SizedBox(height: 4),
        ShadButton.outline(
          key: const Key('restore-pick'),
          enabled: !view.working,
          onPressed: controller.pickBackupFolder,
          child: const Text('Open a backup folder…'),
        ),
        if (view.chosen case final chosen?) ...[
          const SizedBox(height: 12),
          _Selectable(chosen, style: mutedText(theme)),
        ],
        if (view.working) ...[
          const SizedBox(height: 8),
          const Text('Reading…'),
        ],
        if (plan != null) ...[
          const SizedBox(height: 8),
          Text('Add: ${plan.count(RestoreGroup.add)}'),
          Text('Merge: ${plan.count(RestoreGroup.merge)}'),
          Text('Same: ${plan.count(RestoreGroup.same)}'),
          Text(
            'Deleted in the account, stays deleted: '
            '${plan.count(RestoreGroup.deleted)}',
          ),
          Text('Not valid, skipped: ${plan.notValid}'),
          if (plan.tooLarge > 0)
            Text('Too large to merge, kept as they are: ${plan.tooLarge}'),
          const SizedBox(height: 8),
          if (writes == 0)
            const Text('Nothing to restore.')
          else
            ShadButton(
              key: const Key('restore-run'),
              enabled: !view.working,
              onPressed: controller.runRestore,
              child: Text('Restore $writes ${writes == 1 ? 'link' : 'links'}'),
            ),
        ],
        if (view.result case final result?) ...[
          const SizedBox(height: 8),
          Text(result),
        ],
        if (view.error case final error?) ...[
          const SizedBox(height: 8),
          Text(
            error,
            style: DefaultTextStyle.of(context).style
                .copyWith(color: theme.colorScheme.destructive),
          ),
        ],
      ],
    );
  }
}
