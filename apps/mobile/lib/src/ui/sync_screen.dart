import 'package:material_ui/material_ui.dart';

import '../mobile_controller.dart';

/// Paste a server URL and a token, check the connection, or disconnect
/// (GH20-AC1 to GH20-AC3, GH20-AC6).
///
/// The token field is a password field, and it is empty after Save. The
/// screen never shows the saved token.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key, required this.controller});

  final MobileController controller;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _url = TextEditingController();
  final _token = TextEditingController();
  String? _message;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _url.text = widget.controller.serverUrl ?? '';
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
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

  Future<void> _disconnect() async {
    setState(() => _busy = true);
    await widget.controller.disconnect();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = 'Sync is off.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sync')),
    body: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final serverUrl = widget.controller.serverUrl;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (serverUrl != null) ...[
              Text(serverUrl, key: const ValueKey('saved-url')),
              const Text('A token is saved.'),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  key: const ValueKey('disconnect'),
                  onPressed: _busy ? null : _disconnect,
                  child: const Text('Disconnect'),
                ),
              ),
              const SizedBox(height: 24),
            ],
            TextField(
              key: const ValueKey('server-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Server URL'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('token'),
              controller: _token,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Token'),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: const ValueKey('save-sync'),
                onPressed: _busy ? null : _save,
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
  );
}
