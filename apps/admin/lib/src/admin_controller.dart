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
      login = account.login.isEmpty ? '(no GitHub user)' : account.login,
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
  AdminController(this._api);

  final AdminApi _api;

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
  }

  void _changed() => onChange?.call();
}
