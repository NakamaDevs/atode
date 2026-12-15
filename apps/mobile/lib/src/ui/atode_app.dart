import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart';
import '../mobile_controller.dart';
import '../pigeon/share_api.g.dart';
import '../share_inbox.dart';
import 'archive_screen.dart';
import 'parts.dart';
import 'sync_screen.dart';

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
    this.defaultServerUrl = SyncScreen.productionServerUrl,
  });

  final MobileController controller;

  /// The server URL of the sync screen when no server is saved (GH-87).
  final String defaultServerUrl;

  /// Opens a saved link outside the app (GH-85). Null uses the real
  /// channel.
  final LinkLauncher? openLink;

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
  }

  void _resumed() {
    if (widget.inbox != null) _readInbox();
    unawaited(_controller.sync());
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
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
    this.defaultServerUrl = SyncScreen.productionServerUrl,
  });

  final MobileController controller;

  /// The server URL of the sync screen when no server is saved (GH-87).
  final String defaultServerUrl;

  /// Opens a saved link outside the app (GH-85).
  final LinkLauncher openLink;

  // The list bounces on Android too: PullToSync reads how far it is pulled.
  static const _physics = BouncingScrollPhysics(
    parent: AlwaysScrollableScrollPhysics(),
  );

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final links = controller.liveLinks;
    final lines = [?controller.status, ?controller.syncLine];
    return AppScreen(
      title: 'Atode',
      actions: [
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
              ),
            ),
          ),
        ),
      ],
      body: PullToSync(
        onSync: controller.sync,
        child: links.isEmpty
            ? ListView(
                key: const ValueKey('links'),
                physics: _physics,
                padding: const EdgeInsets.all(24),
                children: const [
                  SizedBox(height: 120),
                  Text('No saved links yet.', textAlign: TextAlign.center),
                  SizedBox(height: 8),
                  Text(
                    'Share a link to Atode from another app.',
                    textAlign: TextAlign.center,
                  ),
                ],
              )
            : ListView.separated(
                key: const ValueKey('links'),
                physics: _physics,
                padding: EdgeInsets.zero,
                itemCount: links.length,
                separatorBuilder: (_, _) =>
                    const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                itemBuilder: (context, i) =>
                    _LinkRow(link: links[i], openLink: openLink),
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

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.link, required this.openLink});

  final Link link;
  final LinkLauncher openLink;

  /// Opens the link in the default browser (GH-85). When the link does not
  /// open, a message says so: a tap never does nothing.
  Future<void> _open(BuildContext context) async {
    final result = await openSavedLink(link.url, openLink);
    if (result == OpenLinkResult.opened || !context.mounted) return;
    ShadToaster.maybeOf(context)?.show(
      ShadToast.destructive(
        key: const ValueKey('open-link-error'),
        title: const Text('Could not open the link'),
        description: Text(switch (result) {
          OpenLinkResult.notSupported => 'Atode opens only web links.',
          _ => 'Try again, or check your default browser in Settings.',
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final host = Uri.tryParse(link.url)?.host ?? '';
    // One node for the row: it reads the title, a line break, and the
    // host, as the Material list tile did (GH60-AC15). It is a link with a
    // tap action, so a screen reader and the E2E can open it (GH-85).
    return MergeSemantics(
      key: const ValueKey('link-row'),
      child: Semantics(
        link: true,
        onTap: () => _open(context),
        child: GestureDetector(
          // The whole row takes the tap, the space between the lines too.
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => _open(context),
          // A long press is not a tap: without this, the tap fires when
          // the finger lifts after a long press.
          onLongPress: () {},
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  link.title.isEmpty ? link.url : link.title,
                  style: theme.textTheme.p.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(host, style: mutedStyle(theme)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
