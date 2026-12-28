import 'dart:async';

import 'package:atode_theme/anchored_list.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import '../mobile_controller.dart';
import '../navigation.dart';
import '../pigeon/share_api.g.dart';
import '../share_inbox.dart';
import 'home_screen.dart';
import 'kept_status.dart';
import 'link_row.dart';
import 'parts.dart';
import 'settings_view.dart';
import 'tag_filter.dart';

/// The app: the saved links, and the result of the last share.
///
/// It reads the share inbox on start and on resume (V2-AC9, V2-AC10,
/// V2-AC13). A share that Android could not write to the inbox comes through
/// [ShareHost] or [ShareReceiver] (GH-169). Shares are saved one at a time.
/// It syncs on start and on resume (GH20-AC4).
class AtodeMobileApp extends StatefulWidget {
  const AtodeMobileApp({
    super.key,
    required this.controller,
    this.host,
    this.inbox,
    this.openLink,
    this.linkActions,
    this.defaultServerUrl = SettingsView.productionServerUrl,
  });

  final MobileController controller;

  /// The server URL in Settings when no server is saved (GH-87).
  final String defaultServerUrl;

  /// Opens a saved link outside the app (GH-85). Null uses the real
  /// channel.
  final LinkLauncher? openLink;

  /// The browsers and the share sheet of the swipe actions on a saved
  /// link (GH-85). Null uses the real channel.
  final LinkActions? linkActions;

  /// The platform side. Null uses the real channel.
  final ShareHost? host;

  /// The share inbox, or null when the platform has none.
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

  static bool get _onAndroid => defaultTargetPlatform == TargetPlatform.android;

  void _readInbox() => _enqueue(() => widget.inbox!.drain(_receive));

  Future<bool> _receive(SharedItem item) async {
    final handled = await _controller.receive(item);
    // The file goes away after this call. Before that, the message must be
    // in the saved state of the activity, which a frame sends (GH169-AC3).
    // A hidden app has no frames.
    if (_onAndroid && WidgetsBinding.instance.framesEnabled) {
      await WidgetsBinding.instance.endOfFrame;
    }
    return handled;
  }

  @override
  void onShare(SharedItem item) {
    // An item with no data says that a new share is in the inbox (GH-169).
    if (widget.inbox != null && item == SharedItem()) return _readInbox();
    _enqueue(() => _controller.receive(item));
  }

  void _enqueue(Future<void> Function() step) {
    _queue = _queue.then((_) => step()).catchError((Object _) {});
    unawaited(_queue);
  }

  @override
  Widget build(BuildContext context) => RootRestorationScope(
    // Null turns it off: iOS does not change (GH169-AC6).
    restorationId: _onAndroid ? 'atode' : null,
    child: KeptStatus(controller: _controller, child: _app()),
  );

  Widget _app() => ShadApp(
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
      builder: (context, _) => HomeScreen(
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

/// The saved links that are not archived, newest first. Pull down to sync
/// (GH20-AC4).
class LinksView extends StatelessWidget {
  const LinksView({
    super.key,
    required this.controller,
    required this.openLink,
    required this.linkActions,
    required this.onArchive,
    required this.onSession,
    this.browsers = const [],
    this.openRow,
  });

  final MobileController controller;

  /// Opens a saved link outside the app (GH-85).
  final LinkLauncher openLink;

  /// The browsers and the share sheet of the swipe actions (GH-85).
  final LinkActions linkActions;

  /// Shows the archived links.
  final VoidCallback onArchive;

  /// Shows the session with this tag (GH126-AC3).
  final void Function(String tag) onSession;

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
    final links = controller.live;
    return DestinationView(
      title: Destination.links.label,
      count: links.length,
      actions: [
        IconAction(
          buttonKey: const ValueKey('open-filter'),
          label: 'Filter by tag',
          icon: const Icon(LucideIcons.listFilter),
          onPressed: () => showTagFilter(context, controller),
        ),
        IconAction(
          buttonKey: const ValueKey('open-archive'),
          label: 'Archived links',
          icon: const Icon(LucideIcons.archive),
          onPressed: onArchive,
        ),
      ],
      body: _Filtered(
        controller: controller,
        child: PullToSync(
          onSync: controller.sync,
          child: links.length == 0
              ? ListView(
                  key: const ValueKey('links'),
                  // The other destinations show while this list stays in the tree,
                  // so it must not use the shared scroll controller.
                  primary: false,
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
                  prototype: const LinkRowPrototype(),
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
                        onSession: onSession,
                      ),
                      // Its page loads.
                      null => const SizedBox.expand(),
                    },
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
