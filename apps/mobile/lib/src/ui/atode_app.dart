import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import '../mobile_controller.dart';
import '../pigeon/share_api.g.dart';
import '../share_inbox.dart';
import 'archive_screen.dart';
import 'parts.dart';
import 'sessions_screen.dart';
import 'swipe_actions.dart';
import 'sync_screen.dart';
import 'tag_filter.dart';

/// The app: the saved links, and the result of the last share.
///
/// When it starts, it listens for warm shares (V2-AC10), then takes the
/// share that started it, once (V2-AC9). On iOS it reads the App Group
/// inbox on start and on resume (V2-AC13). Shares are saved one at a time.
/// It syncs on start and on resume (GH20-AC4).
class AtodeMobileApp extends StatefulWidget {
  const AtodeMobileApp({
    super.key,
    required this.controller,
    this.host,
    this.inbox,
    this.openLink,
    this.linkActions,
    this.defaultServerUrl = SyncScreen.productionServerUrl,
  });

  final MobileController controller;

  /// The server URL of the sync screen when no server is saved (GH-87).
  final String defaultServerUrl;

  /// Opens a saved link outside the app (GH-85). Null uses the real
  /// channel.
  final LinkLauncher? openLink;

  /// The browsers and the share sheet of the swipe actions on a saved
  /// link (GH-85). Null uses the real channel.
  final LinkActions? linkActions;

  /// The platform side. Null uses the real channel.
  final ShareHost? host;

  /// The iOS share inbox, or null when the platform has none.
  final ShareInboxReader? inbox;

  @override
  State<AtodeMobileApp> createState() => _AtodeMobileAppState();
}

class _AtodeMobileAppState extends State<AtodeMobileApp>
    implements ShareReceiver {
  Future<void> _queue = Future.value();
  AppLifecycleListener? _lifecycle;
  late final LinkActions _linkActions =
      widget.linkActions ?? PlatformLinkActions();

  /// The installed browsers, read on start and on resume: the person can
  /// install or remove one while Atode is in the background.
  List<WebBrowser> _browsers = const [];

  /// The saved-link row whose swipe buttons show, or null.
  final _openRow = ValueNotifier<Object?>(null);

  MobileController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    ShareReceiver.setUp(this);
    _enqueue(() async {
      try {
        await _controller.load();
      } on Object {
        // An unreadable list must not stop the share: Android sends the
        // later ones only after this call.
      }
      final pending = await (widget.host ?? ShareHost()).takePendingShare();
      if (pending != null) await _controller.receive(pending);
      // A sync can wait for the network: the shares do not wait for it.
      unawaited(_controller.sync());
    });
    if (widget.inbox != null) _readInbox();
    _lifecycle = AppLifecycleListener(onResume: _resumed);
    unawaited(_findBrowsers());
  }

  void _resumed() {
    if (widget.inbox != null) _readInbox();
    unawaited(_controller.sync());
    unawaited(_findBrowsers());
  }

  Future<void> _findBrowsers() async {
    List<WebBrowser> found;
    try {
      found = orderBrowsers(await _linkActions.browsers());
    } on Object {
      // No browser list: the row keeps its other actions.
      found = const [];
    }
    if (mounted) setState(() => _browsers = found);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _openRow.dispose();
    ShareReceiver.setUp(null);
    super.dispose();
  }

  static Future<bool> _openExternal(Uri url) =>
      LinkHost().openExternal(url.toString());

  void _readInbox() => _enqueue(() => widget.inbox!.drain(_controller.receive));

  @override
  void onShare(SharedItem item) => _enqueue(() => _controller.receive(item));

  void _enqueue(Future<void> Function() step) {
    _queue = _queue.then((_) => step()).catchError((Object _) {});
    unawaited(_queue);
  }

  @override
  Widget build(BuildContext context) => ShadApp(
    title: 'Atode',
    theme: atodeLightTheme,
    darkTheme: atodeDarkTheme,
    themeMode: ShadThemeMode.system,
    // shad gives plain text no font. This makes Inter the font of each
    // text that names no style (GH60-AC13).
    builder: (context, child) {
      final theme = ShadTheme.of(context);
      return DefaultTextStyle(
        style: theme.textTheme.p.copyWith(color: theme.colorScheme.foreground),
        child: child!,
      );
    },
    home: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => LinksScreen(
        controller: _controller,
        openLink: widget.openLink ?? _openExternal,
        linkActions: _linkActions,
        browsers: _browsers,
        openRow: _openRow,
        defaultServerUrl: widget.defaultServerUrl,
      ),
    ),
  );
}

/// The saved links that are not archived, newest first, with the status line and the sync line
/// at the bottom. Pull down to sync (GH20-AC4).
class LinksScreen extends StatelessWidget {
  const LinksScreen({
    super.key,
    required this.controller,
    required this.openLink,
    required this.linkActions,
    this.browsers = const [],
    this.openRow,
    this.defaultServerUrl = SyncScreen.productionServerUrl,
  });

  final MobileController controller;

  /// The server URL of the sync screen when no server is saved (GH-87).
  final String defaultServerUrl;

  /// Opens a saved link outside the app (GH-85).
  final LinkLauncher openLink;

  /// The browsers and the share sheet of the swipe actions (GH-85).
  final LinkActions linkActions;

  /// The installed browsers, in the order of the buttons.
  final List<WebBrowser> browsers;

  /// The row whose swipe buttons show: one row at a time.
  final ValueNotifier<Object?>? openRow;

  // The list bounces on Android too: PullToSync reads how far it is pulled.
  static const _physics = BouncingScrollPhysics(
    parent: AlwaysScrollableScrollPhysics(),
  );

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final links = controller.live;
    final lines = [?controller.status, ?controller.syncLine];
    return AppScreen(
      title: 'Atode',
      actions: [
        IconAction(
          buttonKey: const ValueKey('open-filter'),
          label: 'Filter by tag',
          icon: const Icon(LucideIcons.listFilter),
          onPressed: () => showTagFilter(context, controller),
        ),
        IconAction(
          buttonKey: const ValueKey('open-sessions'),
          label: 'Sessions',
          icon: const Icon(LucideIcons.layers),
          onPressed: () => showSessions(context, controller, openLink),
        ),
        IconAction(
          buttonKey: const ValueKey('open-archive'),
          label: 'Archived links',
          icon: const Icon(LucideIcons.archive),
          onPressed: () => Navigator.of(context).push(
            ShadPageRoute<void>(
              builder: (_) => ArchiveScreen(controller: controller),
            ),
          ),
        ),
        IconAction(
          buttonKey: const ValueKey('open-sync'),
          label: 'Sync settings',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: () => Navigator.of(context).push(
            ShadPageRoute<void>(
              builder: (_) => SyncScreen(
                controller: controller,
                defaultServerUrl: defaultServerUrl,
                openLink: openLink,
              ),
            ),
          ),
        ),
      ],
      body: _Filtered(
        controller: controller,
        child: PullToSync(
          onSync: controller.sync,
          child: links.length == 0
              ? ListView(
                  key: const ValueKey('links'),
                  physics: _physics,
                  padding: const EdgeInsets.all(24),
                  children: controller.filterTags.isNotEmpty
                      ? [
                          const SizedBox(height: 120),
                          Text(
                            controller.filterTags.length == 1
                                ? 'No links with this tag.'
                                : 'No links with these tags.',
                            textAlign: TextAlign.center,
                          ),
                        ]
                      : const [
                          SizedBox(height: 120),
                          Text(
                            'No saved links yet.',
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Share a link to Atode from another app.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                )
              : AnchoredList(
                  key: const ValueKey('links'),
                  changes: controller,
                  move: () => links.move,
                  length: () => links.length,
                  onVisible: links.visible,
                  onScrolling: (value) => links.scrolling = value,
                  onSettled: controller.keepPlace,
                  physics: _physics,
                  prototype: const RowPrototype(padding: LinkRow.padding),
                  itemBuilder: (context, i) => SeparatedRow(
                    first: i == 0,
                    child: switch (links[i]) {
                      final link? => LinkRow(
                        key: ValueKey(link.normalizedUrl),
                        link: link,
                        openLink: openLink,
                        linkActions: linkActions,
                        browsers: browsers,
                        openRow: openRow,
                        trailing: switch (sessionTagOf(link)) {
                          final tag? => SessionLabel(
                            tag: tag,
                            onPressed: () =>
                                showSession(context, controller, openLink, tag),
                          ),
                          null => null,
                        },
                      ),
                      // Its page loads.
                      null => const SizedBox.expand(),
                    },
                  ),
                ),
        ),
      ),
      bottom: lines.isEmpty
          ? null
          : ColoredBox(
              key: const ValueKey('status'),
              color: theme.colorScheme.muted,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final line in lines) Text(line)],
                  ),
                ),
              ),
            ),
    );
  }
}

/// The list, with the active filter above it (GH126-AC5).
class _Filtered extends StatelessWidget {
  const _Filtered({required this.controller, required this.child});

  final MobileController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (controller.filterTags.isNotEmpty)
        TagFilterBar(controller: controller),
      Expanded(child: child),
    ],
  );
}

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

/// A link in a list. A tap opens it. [trailing] has its own tap.
///
/// With [linkActions], a swipe shows the browsers, Share, and Copy link
/// (GH-121).
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.link,
    required this.openLink,
    this.trailing,
    this.linkActions,
    this.browsers = const [],
    this.openRow,
  });

  static const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);

  final Link link;
  final LinkLauncher openLink;
  final Widget? trailing;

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
    // One node for the row: it reads the title, a line break, and the
    // host, as the Material list tile did (GH60-AC15). It is a link with a
    // tap action, so a screen reader and the E2E can open it (GH-85). The
    // swipe buttons are custom actions of the same node.
    Widget row = MergeSemantics(
      key: const ValueKey('link-row'),
      child: Semantics(
        link: true,
        onTap: () => _open(context),
        customSemanticsActions: linkActions == null
            ? null
            : swipeSemanticsActions([...startActions, ...endActions]),
        child: GestureDetector(
          // The whole row takes the tap, the space between the lines too.
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => _open(context),
          // A long press is not a tap: without this, the tap fires when
          // the finger lifts after a long press.
          onLongPress: () {},
          child: Padding(
            padding: padding,
            child: LinkText(link: link),
          ),
        ),
      ),
    );
    final trailing = this.trailing;
    if (trailing != null) {
      row = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: row),
          Center(widthFactor: 1, child: trailing),
        ],
      );
    }
    if (linkActions == null) return row;
    // The trailing widget moves with the row, so a swipe can start on it.
    return SwipeActions(
      key: const ValueKey('link-swipe'),
      group: openRow,
      startActions: startActions,
      endActions: endActions,
      child: row,
    );
  }
}
