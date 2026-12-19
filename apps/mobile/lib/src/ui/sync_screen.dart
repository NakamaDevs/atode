import 'dart:async';

import 'package:atode_client/atode_client.dart' show accountDeletionPage;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../link_opener.dart' show LinkLauncher;
import '../mobile_controller.dart';
import 'parts.dart';

/// Sign in with a passkey on iOS (GH22-AC11), or paste a server URL and a
/// token, check the connection, or sign out (GH20-AC1 to GH20-AC3,
/// GH20-AC6).
///
/// The token field is a password field, and it is empty after Save. The
/// screen never shows the saved token.
class SyncScreen extends StatefulWidget {
  const SyncScreen({
    super.key,
    required this.controller,
    this.defaultServerUrl = productionServerUrl,
    this.openLink,
  });

  final MobileController controller;

  /// Opens a web page outside the app: here the account deletion page of
  /// the server. Null hides "Delete account…".
  final LinkLauncher? openLink;

  /// The server URL that the screen shows when no server is saved. A
  /// gallery gives a synthetic host (GH-87).
  final String defaultServerUrl;

  /// The Atode server, for a person who does not run their own.
  static const productionServerUrl = 'https://atode.nakamadevs.com/';

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _url = TextEditingController();
  final _token = TextEditingController();
  final _urlFocus = FocusNode();
  final _tokenFocus = FocusNode();
  String? _message;
  var _busy = false;

  /// Whether the phone can sign in with GitHub: iOS 17.4 or later
  /// (GH22-AC11).
  var _github = false;

  @override
  void initState() {
    super.initState();
    _url.text = widget.controller.serverUrl ?? widget.defaultServerUrl;
    unawaited(
      widget.controller.gitHubSignInAvailable().then((available) {
        if (mounted && available) setState(() => _github = true);
      }),
    );
  }

  /// The passkey sheet is on iOS only for now. Android follows after #67.
  bool get _passkeys => defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _passkey() =>
      _signIn(() => widget.controller.signInWithPasskey(serverUrl: _url.text));

  Future<void> _gitHub() =>
      _signIn(() => widget.controller.signInWithGitHub(serverUrl: _url.text));

  Future<void> _signIn(Future<String> Function() signIn) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final message = await signIn();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    _urlFocus.dispose();
    _tokenFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await widget.controller.connect(
      serverUrl: _url.text,
      token: _token.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result.message;
      // Refused input keeps the token, so the person can correct the URL.
      if (result.stored) _token.clear();
    });
  }

  /// Opens the deletion page of [server] in the browser. The server page
  /// asks the person to sign in and to confirm; the app deletes nothing.
  Future<void> _deleteAccount(String server) async {
    final Uri page;
    try {
      page = accountDeletionPage(server);
    } on FormatException {
      setState(() => _message = 'The server address is not valid.');
      return;
    }
    var opened = false;
    try {
      opened = await widget.openLink!(page);
    } on Object {
      opened = false;
    }
    if (!mounted || opened) return;
    setState(() => _message = 'Open $page in a browser to delete the account.');
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await widget.controller.signOut();
    if (!mounted) return;
    setState(() {
      _busy = false;
      // The connection line says "Sync is off." (GH22-AC19).
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) => EdgeSwipeBack(
    child: AppScreen(
      title: 'Sync',
      leading: IconAction(
        buttonKey: const ValueKey('sync-back'),
        label: 'Back',
        icon: const Icon(LucideIcons.arrowLeft),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final serverUrl = widget.controller.serverUrl;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.controller.connection,
                key: const ValueKey('connection'),
              ),
              const SizedBox(height: 8),
              if (serverUrl != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ShadButton.outline(
                    key: const ValueKey('sign-out'),
                    enabled: !_busy,
                    onPressed: _signOut,
                    child: const Text('Sign out'),
                  ),
                ),
              if (serverUrl != null && widget.openLink != null) ...[
                const SizedBox(height: 12),
                const Text(
                  'Delete account deletes the account and all its data on '
                  'this server. The page opens in the browser. It offers a '
                  'backup first, and asks you to confirm.',
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ShadButton.destructive(
                    key: const ValueKey('delete-account'),
                    enabled: !_busy,
                    onPressed: () => _deleteAccount(serverUrl),
                    child: const Text('Delete account…'),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Field(
                label: 'Server URL',
                focusNode: _urlFocus,
                child: ShadInput(
                  key: const ValueKey('server-url'),
                  controller: _url,
                  focusNode: _urlFocus,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                ),
              ),
              if (_passkeys) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ShadButton(
                    key: const ValueKey('passkey-sign-in'),
                    enabled: !_busy,
                    onPressed: _passkey,
                    leading: const Icon(LucideIcons.keyRound),
                    child: const Text('Sign in with a passkey'),
                  ),
                ),
                if (_github) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ShadButton.outline(
                      key: const ValueKey('github-sign-in'),
                      enabled: !_busy,
                      onPressed: _gitHub,
                      leading: const Icon(LucideIcons.logIn),
                      child: const Text('Sign in with GitHub'),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const Text('Or use a token instead'),
              ],
              const SizedBox(height: 12),
              Field(
                label: 'Token',
                focusNode: _tokenFocus,
                child: ShadInput(
                  key: const ValueKey('token'),
                  controller: _token,
                  focusNode: _tokenFocus,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: ShadButton(
                  key: const ValueKey('save-sync'),
                  enabled: !_busy,
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ),
              if (_message case final message?) ...[
                const SizedBox(height: 16),
                Text(message, key: const ValueKey('sync-message')),
              ],
            ],
          );
        },
      ),
    ),
  );
}
