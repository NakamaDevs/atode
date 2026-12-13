/// The stub GitHub of the development stack (GH48-AC4).
///
/// The same stub as the E2E tests ([StubGitHub]), with the stack owner as
/// its only user: GitHub user 1, `atode-dev-owner`. The AppHost puts that
/// ID on the admin list, so a sign-in through the stub opens the admin site
/// of the stack. No real GitHub account and no secret are necessary.
library;

import 'stub_github.dart';

/// The GitHub ID of the stack owner. `apphost/apphost.mts` uses it too.
const devOwnerId = 1;

/// The GitHub login of the stack owner.
const devOwnerLogin = 'atode-dev-owner';

/// Starts the stub on [port] of the loopback interface.
Future<StubGitHub> startDevGitHubStub({required int port}) async =>
    (await StubGitHub.start(port: port))
      ..userId = devOwnerId
      ..login = devOwnerLogin;
