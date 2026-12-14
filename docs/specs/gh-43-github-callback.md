# GH-43 spec: stale GitHub sign-in callbacks

Issue [#43](https://github.com/NakamaDevs/atode/issues/43) extends
[M8-AC8](m8-accounts-tokens.md#sign-in-with-github) and
[M10-AC8](m10-web-app.md#the-web-app).

A browser can restore an old callback tab after the state cookie expires.
The callback still redirects to `/?signin=failed`. The web app checks the
current session before it decides whether to show a failure notice.

## Server warnings

```gherkin
Scenario: GH43-AC1 Explain a missing state cookie
  Given the callback includes a code and state but no atode_oauth cookie
  When the server handles the callback
  Then it logs one warning with the message "GitHub sign-in failed: no state cookie"
  And the warning contains neither the authorization code nor the state
```

Proof: the [server integration test](../../packages/atode_server/test/integration/github_sign_in_test.dart)
and the [server release evidence](../../evidence/server-v0.7.0/NOTES.md).

```gherkin
Scenario: GH43-AC2 Report a state mismatch
  Given the callback state differs from the state in the cookie
  When the server handles the callback
  Then it logs "GitHub sign-in failed: state mismatch" once
  And the warning contains no authorization code, state or cookie value

Scenario: GH43-AC2 Report only the GitHub error code
  Given GitHub returned an error parameter
  When the server handles the callback
  Then the server logs one warning with the reason for that error
    | Error parameter  | Reason                          |
    | access_denied    | GitHub sent error access_denied |
    | Not a plain word | GitHub sent error (unknown)     |
  And the warning contains no authorization code, state or cookie value

Scenario: GH43-AC2 Explain an incomplete callback
  Given the callback has a state but no code or error parameter
  When the server handles the callback
  Then it logs "GitHub sign-in failed: no code or state in the callback" once
  And the warning contains no state or cookie value
```

Proof: the [server integration tests](../../packages/atode_server/test/integration/github_sign_in_test.dart).

## Browser address and notice

```gherkin
Scenario: GH43-AC3 Keep a signed-in browser on the library page
  Given the browser has a valid web session
  When it opens a stale GitHub callback URL
  Then the web app shows the signed-in view without a failure notice
  And the address returns to / without the signin query

Scenario: GH43-AC3 Preserve unrelated address parameters
  Given the address is /?a=1&signin=not-invited&b=2#top
  When the web app reads the sign-in result
  Then history.replaceState changes the address to /?a=1&b=2#top
```

Proof: the [address tests](../../apps/web/test/address_test.dart) and the
[M10 browser test](../../e2e/scenarios/m10_web_app_test.dart) with the local GitHub stub.

```gherkin
Scenario: GH43-AC4 Show the failure to a signed-out browser
  Given the browser has no web session
  When the web app loads after a failed GitHub callback
  Then it shows "Sign-in with GitHub failed. Try again."
  And the address returns to / without the signin query
```

Proof: the [M10 browser test](../../e2e/scenarios/m10_web_app_test.dart) and
the [web release evidence](../../evidence/web-v0.1.1/NOTES.md).
