import 'dart:async';

import 'package:atode_client/atode_client.dart';

import 'account_api.dart';

/// How many links the app shows: the newest ones (M10-AC6).
const shownLinks = 500;

/// Where the app is.
enum Phase { loading, signedOut, signedIn }

/// What the user asked to do with a client, before they confirm it.
enum ClientAction { rotate, revoke }

/// A link as the app shows it (M10-AC9).
class LinkRow {
  LinkRow(LinkData link)
    : title = link.title.isEmpty ? link.url : link.title,
      url = link.url,
      site = Uri.tryParse(link.url)?.host ?? '',
      saved = dateText(link.savedAt),
      state = link.archivedAt != null
          ? 'archived'
          : link.readAt != null
          ? 'read'
          : 'unread';

  final String title;
  final String url;
  final String site;
  final String saved;
  final String state;
}

/// A client as the app shows it (M10-AC10).
class ClientRow {
  ClientRow(ClientInfo client)
    : id = client.id,
      label = client.label,
      created = dateText(client.createdAt),
      lastUsed = client.lastUsedAt == null
          ? 'never'
          : dateText(client.lastUsedAt!),
      revoked = client.revokedAt != null;

  final UuidValue id;
  final String label;
  final String created;
  final String lastUsed;
  final bool revoked;
}

/// A date as `YYYY-MM-DD` in the browser's time zone.
String dateText(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// The text for the `signin` query parameter that the server's sign-in
/// callback adds (M10-AC8).
String? signInNotice(String? signin) => switch (signin) {
  'not-invited' =>
    'This GitHub account is not invited to Atode. Ask the owner for an '
        'invitation.',
  'failed' => 'Sign-in with GitHub failed. Try again.',
  _ => null,
};

/// The state and the actions of the web app. The view renders [phase] and
/// the fields, and calls the actions. [onChange] runs after each change.
class AppController {
  AppController(this._api, {this.copyText});

  final AccountApi _api;

  /// Writes a text to the clipboard. The browser gives it in main.dart.
  final Future<void> Function(String text)? copyText;

  void Function()? onChange;

  Phase phase = Phase.loading;

  /// A sign-in notice, or the message of a failed call.
  String? notice;

  String login = '';
  List<LinkRow> links = const [];
  List<ClientRow> clients = const [];

  /// The token that was just created or rotated, shown once (M10-AC11).
  /// The app forgets it in [closeToken].
  String? shownToken;

  /// The label of the client of [shownToken].
  String? shownTokenLabel;

  /// True after the copy button copied [shownToken].
  bool copied = false;

  /// The client action that waits for a confirmation on the page.
  ({UuidValue id, ClientAction action})? confirming;

  /// True while a call runs. The view disables the buttons.
  bool busy = false;

  /// Loads the page. [signin] is the `signin` query parameter.
  Future<void> start({String? signin}) async {
    notice = signInNotice(signin);
    await _run(clearNotice: false, () async {
      login = await _api.me();
      phase = Phase.signedIn;
      notice = null;
      await _reload();
    });
  }

  /// Adds a client with [label] and shows its token once (M10-AC11).
  Future<void> addClient(String label) async {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      notice = 'Give the client a name, for example "Work laptop".';
      _changed();
      return;
    }
    await _run(() async {
      _show(await _api.createClient(trimmed));
      await _reload();
    });
  }

  /// Asks for a confirmation on the page before [action] (M10-AC12).
  void ask(UuidValue id, ClientAction action) {
    confirming = (id: id, action: action);
    notice = null;
    _changed();
  }

  /// Drops the pending confirmation.
  void cancel() {
    confirming = null;
    _changed();
  }

  /// Runs the confirmed action (M10-AC12).
  Future<void> confirm() async {
    final pending = confirming;
    if (pending == null) return;
    confirming = null;
    await _run(() async {
      switch (pending.action) {
        case ClientAction.rotate:
          _show(await _api.rotateToken(pending.id));
        case ClientAction.revoke:
          await _api.revokeClient(pending.id);
      }
      await _reload();
    });
  }

  /// Copies [shownToken] to the clipboard.
  Future<void> copyToken() async {
    final token = shownToken;
    final copy = copyText;
    if (token == null || copy == null) return;
    try {
      await copy(token);
      copied = true;
    } catch (_) {
      notice = 'The browser did not allow the copy. Select the token instead.';
    }
    _changed();
  }

  /// Hides the token panel and forgets the token (M10-AC11).
  void closeToken() {
    shownToken = null;
    shownTokenLabel = null;
    copied = false;
    _changed();
  }

  void _show(NewClientToken created) {
    shownToken = created.token;
    shownTokenLabel = created.client.label;
    copied = false;
  }

  Future<void> _reload() async {
    final (recent, all) = await (
      _api.recentLinks(shownLinks),
      _api.listClients(),
    ).wait;
    links = [for (final link in recent) LinkRow(link)];
    clients = [for (final client in all) ClientRow(client)];
  }

  Future<void> _run(
    Future<void> Function() body, {
    bool clearNotice = true,
  }) async {
    busy = true;
    if (clearNotice) notice = null;
    _changed();
    try {
      await body();
    } on SessionEnded {
      _signedOut();
    } on ApiRefused catch (e) {
      notice = e.message;
    } on ParallelWaitError<
      (List<LinkData>?, List<ClientInfo>?),
      (AsyncError?, AsyncError?)
    > catch (e) {
      final errors = [e.errors.$1?.error, e.errors.$2?.error];
      if (errors.any((error) => error is SessionEnded)) {
        _signedOut();
      } else {
        notice = 'The server did not answer. Reload the page to try again.';
      }
    } catch (_) {
      notice = 'The server did not answer. Reload the page to try again.';
    } finally {
      busy = false;
      _changed();
    }
  }

  void _signedOut() {
    phase = Phase.signedOut;
    login = '';
    links = const [];
    clients = const [];
    shownToken = null;
    shownTokenLabel = null;
    confirming = null;
  }

  void _changed() => onChange?.call();
}
