import 'package:atode_client/atode_client.dart';

import 'account_api.dart';

/// The session is too old to delete the account (GH105-AC6).
class SignInAgain implements Exception {
  const SignInAgain();
}

/// The signed-in account, as the page `/delete-account` needs it.
typedef AccountState = ({String name, bool freshSignIn, bool hasGitHub});

/// The calls of the page `/delete-account` (GH-105, GH-106). Each one
/// throws [SessionEnded] when there is no valid web session.
abstract interface class AccountDataApi {
  Future<AccountState> account();

  /// Starts an export, or gives the state of the one that runs.
  Future<ExportStatus> startExport();

  Future<ExportStatus> exportStatus();

  /// Deletes the account and all its data on the server. [confirmation] is
  /// the account name. Throws [SignInAgain] for an old session.
  Future<void> deleteAccount(String confirmation);
}

/// [AccountDataApi] over the generated client.
class ServerAccountDataApi implements AccountDataApi {
  ServerAccountDataApi(this._client);

  final Client _client;

  @override
  Future<AccountState> account() => callServer(() async {
    final me = await _client.account.me();
    return (
      name: me.displayName.isEmpty ? me.githubLogin : me.displayName,
      freshSignIn: me.freshSignIn,
      hasGitHub: me.hasGitHub,
    );
  });

  @override
  Future<ExportStatus> startExport() =>
      callServer(() => _client.account.startExport());

  @override
  Future<ExportStatus> exportStatus() =>
      callServer(() => _client.account.exportStatus());

  @override
  Future<void> deleteAccount(String confirmation) => callServer(() async {
    try {
      await _client.account.deleteAccount(confirmation);
    } on FreshSignInRequired {
      throw const SignInAgain();
    }
  });
}
