import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:material_ui/material_ui.dart';

import '../mobile_controller.dart';
import '../pigeon/share_api.g.dart';
import '../share_inbox.dart';

/// The app: the saved links, and the result of the last share.
///
/// When it starts, it listens for warm shares (V2-AC10), then takes the
/// share that started it, once (V2-AC9). On iOS it reads the App Group
/// inbox on start and on resume (V2-AC13). Shares are saved one at a time.
class AtodeMobileApp extends StatefulWidget {
  const AtodeMobileApp({
    super.key,
    required this.controller,
    this.host,
    this.inbox,
  });

  final MobileController controller;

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
    });
    if (widget.inbox != null) {
      _readInbox();
      _lifecycle = AppLifecycleListener(onResume: _readInbox);
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    ShareReceiver.setUp(null);
    super.dispose();
  }

  void _readInbox() => _enqueue(() => widget.inbox!.drain(_controller.receive));

  @override
  void onShare(SharedItem item) => _enqueue(() => _controller.receive(item));

  void _enqueue(Future<void> Function() step) {
    _queue = _queue.then((_) => step()).catchError((Object _) {});
    unawaited(_queue);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Atode',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF3F51B5)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xFF3F51B5),
      brightness: Brightness.dark,
    ),
    home: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => LinksScreen(controller: _controller),
    ),
  );
}

/// The saved links, newest first, with the status line at the bottom.
class LinksScreen extends StatelessWidget {
  const LinksScreen({super.key, required this.controller});

  final MobileController controller;

  @override
  Widget build(BuildContext context) {
    final links = controller.links;
    final status = controller.status;
    return Scaffold(
      appBar: AppBar(title: const Text('Atode')),
      body: links.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('No saved links yet.'),
                    SizedBox(height: 8),
                    Text(
                      'Share a link to Atode from another app.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              itemCount: links.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) => _LinkRow(link: links[i]),
            ),
      bottomNavigationBar: status == null
          ? null
          : SafeArea(
              child: Container(
                key: const ValueKey('status'),
                color: Theme.of(context).colorScheme.secondaryContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.link});

  final Link link;

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(link.url)?.host ?? '';
    return ListTile(
      key: const ValueKey('link-row'),
      title: Text(
        link.title.isEmpty ? link.url : link.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(host),
    );
  }
}
