import 'dart:async';

import 'admin_api.dart';

/// Where the app is.
enum AdminPhase { loading, signedOut, notAdmin, signedIn }

/// The text of a GitHub id that is not on the admin list (GH13-AC15).
const notAdminText = 'This account is not an admin.';

/// An account as the app shows it (GH13-AC10).
class AccountRow {
  AccountRow(AccountSummary account)
    : id = account.id,
      login = account.login.isNotEmpty
          ? account.login
          // A passkey account has a name and no GitHub login (GH-53).
          : account.displayName.isNotEmpty
          ? account.displayName
          : '(no GitHub user)',
      created = dateText(account.createdAt),
      links = account.links,
      clients = account.clients;

  final String id;
  final String login;
  final String created;
  final int links;
  final int clients;
}

/// A device as the app shows it (GH13-AC11).
class DeviceRow {
  DeviceRow(AdminClient client)
    : id = client.id,
      label = client.label,
      created = dateText(client.createdAt),
      lastUsed = client.lastUsedAt == null
          ? 'never'
          : dateText(client.lastUsedAt!),
      revokedText = client.revokedAt == null
          ? null
          : dateText(client.revokedAt!);

  final String id;
  final String label;
  final String created;
  final String lastUsed;

  /// The revoke date, or null when the device is not revoked.
  final String? revokedText;

  bool get revoked => revokedText != null;
}

/// An invite as the app shows it (GH53-AC12).
class InviteRow {
  InviteRow(Invite invite)
    : id = invite.id,
      note = invite.note.isEmpty ? '(no note)' : invite.note,
      created = dateText(invite.createdAt),
      ends = dateText(invite.expiresAt),
      state = invite.state,
      recovery = invite.accountId != null;

  final String id;
  final String note;
  final String created;
  final String ends;
  final String state;

  /// True for an invite that adds a passkey to an account that exists.
  final bool recovery;

  /// Only an invite that still works can be canceled.
  bool get canCancel => state == 'open';
}

/// A date as `YYYY-MM-DD` in the browser's time zone.
String dateText(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// The text for the `signin` query parameter that the admin sign-in
/// callback adds (GH13-AC15, GH13-AC21).
String? signInNotice(String? signin) => switch (signin) {
  'not-admin' => notAdminText,
  'failed' => 'Sign-in with GitHub failed. Try again.',
  _ => null,
};

/// The state and the actions of the admin app. The view renders [phase] and
/// the fields, and calls the actions. [onChange] runs after each change.
class AdminController {
  AdminController(this._api, {InviteApi? invites, this.copyText})
    : _invites = invites; // ignore: prefer_initializing_formals

  final AdminApi _api;

  /// The invite calls, or null in a build with no invites.
  final InviteApi? _invites;

  /// Writes a text to the clipboard. The browser gives it in main.dart.
  final Future<void> Function(String text)? copyText;

  /// True when the app shows the invite screen.
  bool get invitesOffered => _invites != null;

  List<InviteRow> invites = const [];

  /// The link of the invite that was just made, shown once (GH53-AC12).
  /// The app forgets it in [closeLink].
  String? shownLink;

  /// The note of the invite of [shownLink].
  String? shownLinkFor;

  /// True after the copy button copied [shownLink].
  bool linkCopied = false;

  /// The invite that waits for a cancel confirmation on the page.
  String? cancelingInvite;

  /// Makes an invite link for a new person, with [note] for the list.
  Future<void> createInvite(String note) => _makeInvite(note.trim());

  /// Makes a link that adds one passkey to the opened account
  /// (GH53-AC13).
  Future<void> createRecoveryInvite() async {
    final account = opened;
    if (account == null) return;
    await _makeInvite('Recovery for ${account.login}', accountId: account.id);
  }

  Future<void> _makeInvite(String note, {String? accountId}) async {
    final api = _invites;
    if (api == null) return;
    await _run(() async {
      final made = await api.createInvite(note, accountId: accountId);
      shownLink = made.link;
      shownLinkFor = made.invite.note;
      linkCopied = false;
      await _loadInvites();
    });
  }

  /// Copies [shownLink] to the clipboard.
  Future<void> copyLink() async {
    final link = shownLink;
    final copy = copyText;
    if (link == null || copy == null) return;
    try {
      await copy(link);
      linkCopied = true;
    } catch (_) {
      notice = 'The browser did not allow the copy. Select the link instead.';
    }
    _changed();
  }

  /// Hides the link panel and forgets the link.
  void closeLink() {
    shownLink = null;
    shownLinkFor = null;
    linkCopied = false;
    _changed();
  }

  /// Asks for a confirmation on the page before an invite is canceled.
  void askCancelInvite(String id) {
    cancelingInvite = id;
    notice = null;
    _changed();
  }

  /// Drops the pending cancel.
  void keepInvite() {
    cancelingInvite = null;
    _changed();
  }

  /// Cancels the confirmed invite.
  Future<void> confirmCancelInvite() async {
    final api = _invites;
    final id = cancelingInvite;
    if (api == null || id == null) return;
    cancelingInvite = null;
    await _run(() async {
      await api.cancelInvite(id);
      await _loadInvites();
    });
  }

  Future<void> _loadInvites() async {
    final api = _invites;
    if (api == null) return;
    invites = [for (final invite in await api.listInvites()) InviteRow(invite)];
  }

  void Function()? onChange;

  AdminPhase phase = AdminPhase.loading;

  /// A sign-in notice, or the message of a failed call.
  String? notice;

  String login = '';
  List<AccountRow> accounts = const [];
  String? _cursor;

  /// The account whose devices the page shows, or null for the list.
  AccountRow? opened;
  List<DeviceRow> devices = const [];

  /// The device that waits for a revoke confirmation on the page.
  String? confirming;

  /// True while a call runs. The view disables the buttons.
  bool busy = false;

  /// True when the server has more accounts (GH13-AC13).
  bool get hasMore => _cursor != null;

  /// Loads the page. [signin] is the `signin` query parameter.
  Future<void> start({String? signin}) async {
    notice = signInNotice(signin);
    await _run(clearNotice: false, () async {
      login = await _api.me();
      phase = AdminPhase.signedIn;
      notice = null;
      final page = await _api.accounts();
      accounts = [for (final a in page.accounts) AccountRow(a)];
      _cursor = page.cursor;
      await _loadInvites();
    });
  }

  /// Loads the next page of accounts.
  Future<void> loadMore() async {
    final cursor = _cursor;
    if (cursor == null) return;
    await _run(() async {
      final page = await _api.accounts(cursor: cursor);
      accounts = [...accounts, for (final a in page.accounts) AccountRow(a)];
      _cursor = page.cursor;
    });
  }

  /// Shows the devices of [account].
  Future<void> open(AccountRow account) => _run(() async {
    devices = await _devicesOf(account.id);
    opened = account;
    confirming = null;
  });

  /// Goes back to the account list.
  void back() {
    opened = null;
    devices = const [];
    confirming = null;
    notice = null;
    _changed();
  }

  /// Asks for a confirmation on the page before a revoke (GH13-AC16).
  void ask(String deviceId) {
    confirming = deviceId;
    notice = null;
    _changed();
  }

  /// Drops the pending confirmation.
  void cancel() {
    confirming = null;
    _changed();
  }

  /// Revokes the confirmed device (GH13-AC16).
  Future<void> confirm() async {
    final id = confirming;
    final account = opened;
    if (id == null || account == null) return;
    confirming = null;
    await _run(() async {
      await _api.revoke(id);
      devices = await _devicesOf(account.id);
    });
  }

  Future<List<DeviceRow>> _devicesOf(String accountId) async => [
    for (final c in await _api.clients(accountId)) DeviceRow(c),
  ];

  Future<void> _run(
    Future<void> Function() body, {
    bool clearNotice = true,
  }) async {
    busy = true;
    if (clearNotice) notice = null;
    _changed();
    try {
      await body();
    } on SignedOut {
      _drop(AdminPhase.signedOut);
    } on NotAdmin {
      _drop(AdminPhase.notAdmin);
      notice = notAdminText;
    } catch (_) {
      notice = 'The server did not answer. Reload the page to try again.';
    } finally {
      busy = false;
      _changed();
    }
  }

  void _drop(AdminPhase next) {
    phase = next;
    login = '';
    accounts = const [];
    _cursor = null;
    opened = null;
    devices = const [];
    confirming = null;
    invites = const [];
    shownLink = null;
    shownLinkFor = null;
    cancelingInvite = null;
  }

  void _changed() => onChange?.call();
}
