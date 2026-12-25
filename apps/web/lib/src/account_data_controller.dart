import 'package:atode_client/atode_client.dart';

import 'account_api.dart';
import 'account_data_api.dart';
import 'app_controller.dart' show signInNotice;
import 'passkey_api.dart';

/// The path of the page. The clients open it (GH105-AC1).
const deleteAccountPath = '/delete-account';

/// Where the page is.
enum DataPhase { loading, signedOut, signedIn, deleted }

/// The state and the actions of the page `/delete-account`: a backup of all
/// data first, and the deletion of the account second (GH105-AC2).
class AccountDataController {
  AccountDataController(
    this._api,
    this._passkeys, {
    this.forget,
    Future<void> Function()? pause,
  }) : _pause =
           pause ?? (() => Future<void>.delayed(const Duration(seconds: 1)));

  final AccountDataApi _api;
  final PasskeyApi _passkeys;

  /// Waits between two questions about a running export.
  final Future<void> Function() _pause;

  /// Deletes what this browser tab kept of the account.
  final void Function()? forget;

  void Function()? onChange;

  DataPhase phase = DataPhase.loading;
  String? notice;
  String name = '';

  /// Whether the session can delete the account now (GH105-AC6).
  bool freshSignIn = false;
  bool hasGitHub = true;
  bool busy = false;
  ExportStatus export = ExportStatus(state: 'none');
  bool _watching = false;

  bool get passkeysSupported => _passkeys.supported;
  bool get exportRuns => export.state == 'running';

  /// Loads the page. [signin] is the result of a GitHub sign-in.
  Future<void> start({String? signin}) async {
    await _run(_load);
    // The sign-in of a person who is signed in did not fail.
    if (signin != null && !(phase == DataPhase.signedIn && freshSignIn)) {
      notice = signInNotice(signin) ?? notice;
      _changed();
    }
  }

  Future<void> _load() async {
    final account = await _api.account();
    final status = await _api.exportStatus();
    name = account.name;
    freshSignIn = account.freshSignIn;
    hasGitHub = account.hasGitHub;
    export = status;
    phase = DataPhase.signedIn;
    _watch();
  }

  /// Signs in with a passkey, also for a person whose session is too old
  /// to delete. The page stays (GH105-AC3).
  Future<void> signInWithPasskey() => _run(() async {
    await _passkeys.signIn();
    await _load();
  });

  /// Starts the backup (GH-106).
  Future<void> makeBackup() => _run(() async {
    export = await _api.startExport();
    _watch();
  });

  /// Asks for the state until the export ends.
  Future<void> _watch() async {
    if (_watching) return;
    _watching = true;
    try {
      while (exportRuns && phase == DataPhase.signedIn) {
        _changed();
        await _pause();
        final status = await _api.exportStatus();
        if (phase != DataPhase.signedIn) return;
        export = status;
      }
    } on SessionEnded {
      _signedOut();
    } catch (_) {
      notice = 'The server did not answer. Reload the page to see the backup.';
    } finally {
      _watching = false;
      _changed();
    }
  }

  /// Deletes the account when [typed] is its name (GH105-AC7). The server
  /// checks the name and the sign-in again.
  Future<void> deleteAccount(String typed) async {
    final confirmation = typed.trim();
    if (name.isEmpty || confirmation != name) {
      notice = 'Type the account name, $name, to delete the account.';
      _changed();
      return;
    }
    await _run(() async {
      await _api.deleteAccount(confirmation);
      forget?.call();
      phase = DataPhase.deleted;
      name = '';
      export = ExportStatus(state: 'none');
    });
  }

  Future<void> _run(Future<void> Function() body) async {
    busy = true;
    notice = null;
    _changed();
    try {
      await body();
    } on SessionEnded {
      _signedOut();
    } on SignInAgain {
      freshSignIn = false;
      notice = 'Nothing is deleted. Sign in again, then delete the account.';
    } on ApiRefused catch (e) {
      notice = e.message;
    } on PasskeyCanceled {
      // The person closed the prompt. Nothing changed.
    } on PasskeyFailed catch (e) {
      notice = e.message;
    } catch (_) {
      notice = 'The server did not answer. Reload the page to try again.';
    } finally {
      busy = false;
      _changed();
    }
  }

  void _signedOut() {
    forget?.call();
    phase = DataPhase.signedOut;
    name = '';
    freshSignIn = false;
    export = ExportStatus(state: 'none');
  }

  void _changed() => onChange?.call();
}

/// A file size for a person, such as `1.2 MB`.
String sizeText(int bytes) {
  if (bytes < 1000) return '$bytes bytes';
  if (bytes < 1000000) return '${(bytes / 1000).toStringAsFixed(1)} kB';
  return '${(bytes / 1000000).toStringAsFixed(1)} MB';
}
