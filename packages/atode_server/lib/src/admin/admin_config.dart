import '../auth/github_sign_in.dart';

/// The GitHub user ids of the admins (#13, GH13-AC5), in `access.env`.
const adminIdsVariable = 'ATODE_ADMIN_GITHUB_IDS';

/// Reads the admin list. No value means no admin, so every admin route
/// answers 403. Throws [StateError], naming the variable, on a bad entry.
Set<int> readAdminIds(Map<String, String> environment) =>
    parseGitHubIds(environment[adminIdsVariable], name: adminIdsVariable);

/// The sign-in settings of the "Atode Admin" OAuth App (GH13-AC20). The
/// owner writes `githubAdminClientId` and `githubAdminClientSecret` to
/// `shared/github-admin-oauth.env`. The admin list is the allowlist, and
/// the callback is on [adminOrigin].
GitHubSignInConfig readAdminSignInConfig(
  String? Function(String name) getPassword,
  Map<String, String> environment, {
  required String runMode,
  required Uri adminOrigin,
}) => readSignInConfig(
  getPassword,
  environment,
  runMode: runMode,
  publicOrigin: adminOrigin,
  clientIdPassword: 'githubAdminClientId',
  clientSecretPassword: 'githubAdminClientSecret',
  allowedIdsVariable: adminIdsVariable,
);
