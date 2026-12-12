import 'package:atode_core/atode_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../clipboard_url.dart';
import '../desktop_controller.dart';
import '../mcp_control.dart';

/// The Atode desktop app: sign-in, the link list with details, save, and
/// settings.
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
  Widget build(BuildContext context) => MaterialApp(
    title: 'Atode',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF3F51B5)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xFF3F51B5),
      brightness: Brightness.dark,
    ),
    home: _FocusWatcher(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => switch (controller.signedIn) {
          null => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          false => SignInScreen(controller: controller),
          true => LinksScreen(controller: controller, openUrl: openUrl),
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
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Atode', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                const Text(
                  'Sign in to read and save your links on this computer.',
                ),
                const SizedBox(height: 24),
                TextField(
                  key: const Key('server'),
                  controller: _server,
                  decoration: const InputDecoration(labelText: 'Server'),
                ),
                const SizedBox(height: 16),
                if (!_withToken) ...[
                  FilledButton(
                    onPressed: controller.busy
                        ? null
                        : () => controller.signInWithBrowser(_server.text),
                    child: const Text('Sign in'),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Your browser opens the sign-in page of the server.',
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => setState(() => _withToken = true),
                    child: const Text('Use a token instead'),
                  ),
                ] else ...[
                  TextField(
                    key: const Key('token'),
                    controller: _token,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Token from the web app',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: controller.busy
                        ? null
                        : () => controller.signInWithToken(
                            _token.text,
                            _server.text,
                          ),
                    child: const Text('Sign in with the token'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _withToken = false),
                    child: const Text('Sign in in the browser'),
                  ),
                ],
                if (controller.busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
                if (controller.message case final message?) ...[
                  const SizedBox(height: 16),
                  Text(
                    message,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The link list, the search field, and the details pane (GH30-AC10).
class LinksScreen extends StatefulWidget {
  const LinksScreen({
    super.key,
    required this.controller,
    required this.openUrl,
  });

  final DesktopController controller;
  final void Function(String url) openUrl;

  @override
  State<LinksScreen> createState() => _LinksScreenState();
}

class _LinksScreenState extends State<LinksScreen> {
  late final _search = TextEditingController(text: widget.controller.query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  DesktopController get controller => widget.controller;

  Future<void> _save() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => SaveDialog(
        controller: controller,
        initialUrl: urlFromClipboard(clipboard?.text) ?? '',
      ),
    );
  }

  void _settings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => SettingsScreen(controller: controller),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final selected = controller.selectedLink;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Atode'),
        actions: [
          IconButton(
            tooltip: 'Save a link',
            icon: const Icon(Icons.add_link),
            onPressed: _save,
          ),
          IconButton(
            tooltip: 'Sync now',
            icon: controller.syncing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            onPressed: controller.syncing ? null : controller.syncNow,
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _settings,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('search'),
                    controller: _search,
                    onChanged: controller.setQuery,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search titles and URLs',
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SegmentedButton<LinkFilter>(
                  segments: const [
                    ButtonSegment(
                      value: LinkFilter.unread,
                      label: Text('Unread'),
                    ),
                    ButtonSegment(value: LinkFilter.read, label: Text('Read')),
                    ButtonSegment(
                      value: LinkFilter.archived,
                      label: Text('Archived'),
                    ),
                  ],
                  selected: {controller.filter},
                  showSelectedIcon: false,
                  onSelectionChanged: (value) =>
                      controller.setFilter(value.single),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: _list(context)),
                if (selected != null) ...[
                  const VerticalDivider(width: 1),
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
          _StatusLine(controller: controller),
        ],
      ),
    );
  }

  Widget _list(BuildContext context) {
    final links = controller.links;
    if (links.isEmpty) {
      return Center(
        child: Text(switch ((
          controller.query.trim().isEmpty,
          controller.filter,
        )) {
          (false, _) => 'No links match the search.',
          (true, LinkFilter.unread) => 'No unread links.',
          (true, LinkFilter.read) => 'No read links.',
          (true, LinkFilter.archived) => 'No archived links.',
        }),
      );
    }
    return ListView.builder(
      itemCount: links.length,
      itemBuilder: (context, index) {
        final link = links[index];
        return LinkTile(
          key: const ValueKey('link-tile'),
          link: link,
          synced: !controller.unsynced.contains(link.normalizedUrl),
          selected: link.normalizedUrl == controller.selected,
          controller: controller,
        );
      },
    );
  }
}

/// One row of the list, with the read and archive buttons.
class LinkTile extends StatelessWidget {
  const LinkTile({
    super.key,
    required this.link,
    required this.synced,
    required this.selected,
    required this.controller,
  });

  final Link link;
  final bool synced;
  final bool selected;
  final DesktopController controller;

  @override
  Widget build(BuildContext context) => ListTile(
    selected: selected,
    title: Text(
      link.title.isEmpty ? link.url : link.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Row(
      children: [
        Flexible(
          // With no title, the first line is the URL, so this line names
          // only its host.
          child: Text(
            link.title.isEmpty
                ? (Uri.tryParse(link.url)?.host ?? '')
                : link.url,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!synced) ...[const SizedBox(width: 8), const _NotSynced()],
      ],
    ),
    onTap: () => controller.select(link),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!link.isArchived)
          link.isRead
              ? IconButton(
                  tooltip: 'Mark as unread',
                  icon: const Icon(Icons.mark_email_unread_outlined),
                  onPressed: () => controller.setRead(link, false),
                )
              : IconButton(
                  tooltip: 'Mark as read',
                  icon: const Icon(Icons.done),
                  onPressed: () => controller.setRead(link, true),
                ),
        if (!link.isArchived)
          IconButton(
            tooltip: 'Archive',
            icon: const Icon(Icons.archive_outlined),
            onPressed: () => controller.archive(link),
          ),
      ],
    ),
  );
}

class _NotSynced extends StatelessWidget {
  const _NotSynced();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: Text(
          'Not synced',
          style: TextStyle(fontSize: 11, color: scheme.onTertiaryContainer),
        ),
      ),
    );
  }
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
    final theme = Theme.of(context);
    String day(DateTime time) => time
        .toLocal()
        .toIso8601String()
        .substring(0, 16)
        .replaceFirst('T', ' ');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SelectableText(
          link.title.isEmpty ? link.url : link.title,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        SelectableText(link.url),
        const SizedBox(height: 16),
        Text('Saved ${day(link.savedAt)}'),
        if (link.readAt case final readAt?) Text('Read ${day(readAt)}'),
        if (link.archivedAt case final archivedAt?)
          Text('Archived ${day(archivedAt)}'),
        if (link.tags.isNotEmpty) Text('Tags: ${link.tags.join(', ')}'),
        Text(synced ? 'Synced' : 'Not synced'),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => openUrl(link.url),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open'),
            ),
            if (link.isRead)
              OutlinedButton(
                key: const Key('details-unread'),
                onPressed: () => controller.setRead(link, false),
                child: const Text('Mark as unread'),
              )
            else
              OutlinedButton(
                key: const Key('details-read'),
                onPressed: () => controller.setRead(link, true),
                child: const Text('Mark as read'),
              ),
            if (!link.isArchived)
              OutlinedButton(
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

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.controller});

  final DesktopController controller;

  @override
  Widget build(BuildContext context) {
    final text = controller.message ?? controller.syncStatus;
    final waiting = controller.unsynced.length;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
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
            Text(waiting == 0 ? controller.serverUrl : '$waiting not synced'),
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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Save a link'),
    content: SizedBox(
      width: 480,
      child: TextField(
        key: const Key('url'),
        controller: _url,
        autofocus: true,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(labelText: 'URL', errorText: _error),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

/// The account, the server, and the local MCP server (GH30-AC13).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final DesktopController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  DesktopController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.checkMcp();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final status = controller.mcpStatus;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Account', style: theme.textTheme.titleMedium),
            ListTile(
              title: const Text('Server'),
              subtitle: Text(controller.serverUrl),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () async {
                  await controller.signOut();
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: const Text('Sign out'),
              ),
            ),
            const SizedBox(height: 24),
            Text('Local MCP server', style: theme.textTheme.titleMedium),
            SwitchListTile(
              title: const Text('Let assistants on this computer use Atode'),
              subtitle: const Text(
                'When this is off, "atode mcp serve" does not start.',
              ),
              value: controller.mcpEnabled,
              onChanged: controller.setMcpEnabled,
              key: const Key('mcp-switch'),
            ),
            const SizedBox(height: 8),
            const Text('Add the server to Claude Code with this line:'),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    controller.mcp.setupLine,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy the set-up line',
                  icon: const Icon(Icons.copy),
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
              McpStatus(signedIn: true, :final serverUrl, :final message) =>
                'The MCP server is signed in on ${serverUrl ?? 'its server'}.'
                    '${message == null ? '' : ' $message'}',
              McpStatus() => 'The MCP server is not signed in.',
            }),
            if (status != null && status.available && !status.signedIn)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: controller.busy ? null : controller.signInMcp,
                  child: const Text('Sign in the MCP server'),
                ),
              ),
            if (controller.message case final message?) ...[
              const SizedBox(height: 16),
              Text(message, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        );
      },
    ),
  );
}
