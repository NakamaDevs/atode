# GH-110 spec: sign up from the sign-in window of the clients

Issue: [#110](https://github.com/NakamaDevs/atode/issues/110).
Builds on [gh-53-client-sign-in.md](gh-53-client-sign-in.md) (passkeys,
invites, the browser hand-off) and
[gh-54-refresh-tokens.md](gh-54-refresh-tokens.md) (device sessions).
Release: the server (the window), and the extension (the options page). The
extension part does not need the new server code.

## Goal

A person with no account selects "Sign in" in a client. In the window that
opens, they use their invite, make a passkey, and go back to the client
signed in. They do not need a second browser tab.

## What exists today

Read from the code on 2026-12-19:

| Question | Web app | Sign-in window of a client |
|---|---|---|
| Passkey sign-in | Yes | Yes, the first action |
| GitHub sign-in of a known account | Yes | Yes, with a consent page |
| GitHub makes a new account | Only for an ID in `ATODE_ALLOWED_GITHUB_IDS` (`publicAccount`) | The same rule, the same function |
| Any other GitHub user | "not invited", nothing stored | `access_denied`, nothing stored |
| An invite makes an account with a passkey | Yes, `/invite#<code>` | **No** |
| An invite together with GitHub | No | No |

So GitHub sign-up already works in the window for a person that the owner
put on the list. The gap is the invite.

## Decisions

1. **The account rules do not change.** A new account needs a live invite,
   or a GitHub ID in `ATODE_ALLOWED_GITHUB_IDS`. The window uses the same
   functions as the web app: `Passkeys.registrationOptions`,
   `Passkeys.register`, and `publicAccount`. The M9 failure limit counts a
   wrong invite in the window as it does in the web app.
2. **The page.** The order is: the passkey, GitHub, a closed section "Have
   an invite? Make an account", and Deny. The section has the invite, the
   name, and "Make a passkey". The API token is never on this page. It is
   the last option in the client.
3. **A link or a code.** The invite field takes the invite link
   (`<server>/invite#<code>`) or the code alone. The page script reads the
   code from the link. A link of another origin stays in the page: its code
   is a secret of that other server. The code never goes in a URL of this
   flow.
4. **The registration belongs to the hand-off.** The page sends
   `"handoff": true` with the invite. The server stores the ID of the
   pending request in the challenge (`auth_challenge.requestId`, which
   exists; no migration). The registration then needs the flow cookie of
   that same request, while the request is live. The server checks this
   before it uses the invite. So a request that ended does not use up an
   invite.
5. **No web session.** As in GH53-AC22, the hand-off sets no session cookie.
6. **The recovery code shows first.** The server shows a recovery code one
   time. So the page cannot go to the client at once. It shows the code and
   "Continue". "Continue" opens the consent page (`/oauth/consent`), with
   Allow and Deny, as after GitHub. Allow makes the one-time code for the
   client. This keeps one way to consent, also for an MCP client (GH51-AC12).
7. **After Deny, or a closed window,** the account and its passkey stay. The
   client gets nothing. The person signs in with the passkey the next time.
8. **The extension.** The options page shows "Sign in" first. The token form
   is in a closed section, "Use an API token instead", below it. "Turn off
   sync" shows above that section for a browser that signed in with a token.
   The stale text about links that stay in the browser goes.

## Security notes

- The challenge is bound to the request, and the request to the cookie of
  the browser. A challenge of a hand-off does not work without it, and does
  not work for a web session. A challenge of the web app does not work in a
  hand-off.
- The answer of the registration holds no one-time code and no token.
- PKCE, `state`, `iss`, and the 60 seconds of the code do not change.
- A request lives 10 minutes, also during a sign-up.

## Acceptance criteria

```gherkin
Scenario: GH110-AC1 The window offers the ways in order
  Given a client opened the sign-in page
  When the page shows
  Then it offers the passkey, then GitHub, then a closed section for an invite, then Deny
  And the page does not name an API token
```

Proof: unit test of the page.

```gherkin
Scenario: GH110-AC2 An invite makes an account in the window
  Given a pending hand-off and a live invite
  When the person makes a passkey with the invite and a name
  Then the server makes the account and the passkey, and uses the invite
  And the answer has the recovery code, no session cookie, and no one-time code
  And it names /oauth/consent as the next page
```

Proof: server integration test.

```gherkin
Scenario: GH110-AC3 Allow gives the client its device session
  Given a person who made an account in the window
  When they select Allow on the consent page
  Then the browser goes to the redirect URI with code, state, and iss
  And the code with the PKCE verifier gives a device session of the new account

Scenario: GH110-AC3 Deny gives the client nothing
  Given a person who made an account in the window
  When they select Deny on the consent page
  Then the client gets access_denied, and the account has no device
```

Proof: server integration test.

```gherkin
Scenario: GH110-AC4 The invite rules stay
  Given a pending hand-off
  When a person sends an unknown, used, canceled, or ended invite
  Then the server answers invite_invalid and stores no account
  And the failure counts in the M9 limit
```

Proof: server integration test.

```gherkin
Scenario: GH110-AC5 The registration needs its own hand-off
  Given a registration challenge that a hand-off got
  When the answer comes with no flow cookie, with the cookie of another request, without the hand-off mark, or after the request ended
  Then the server refuses it, stores no account, and the invite still works

Scenario: GH110-AC5 A web app challenge does not work in a hand-off
  Given a registration challenge that the web app got
  When the answer comes with the hand-off mark
  Then the server refuses it and stores no account
```

Proof: server integration test.

```gherkin
Scenario: GH110-AC6 GitHub makes an account only for a listed ID
  Given a GitHub user with no account
  When they sign in with GitHub in the window
  Then an ID in ATODE_ALLOWED_GITHUB_IDS gets an account and the consent page
  And any other ID gets access_denied, and the server stores nothing
```

Proof: server integration tests of GH53-AC23, and E2E.

```gherkin
Scenario: GH110-AC7 An MCP client has its own consent page
  Given an MCP client opened the sign-in page
  When a person makes an account with an invite
  Then the consent page shows what the MCP client asks for before any code exists
```

Proof: server integration test.

```gherkin
Scenario: GH110-AC8 The token is the last, closed option
  Given the options page of the extension with no sign-in
  When the page shows
  Then "Sign in" is the first action, and the token field is in a closed section below it
  And the page does not say that links stay in this browser

Scenario: GH110-AC8 An open token section stays open
  Given a person who opened the token section
  When the server refuses the token
  Then the section is still open, and the notice shows
```

Proof: component test and E2E.

```gherkin
Scenario: GH110-AC9 Sign up and sign in from the extension
  Given a local server, a synthetic invite, and the extension in Chrome
  When a new person selects "Sign in", pastes the invite link, makes a passkey, and selects Allow
  Then the options page says "Signed in as" with their name, and a saved page reaches the server
  And after a sign-out, the passkey signs the same account in
```

Proof: `e2e/scenarios/gh110_sign_up_test.dart`.

```gherkin
Scenario: GH110-AC10 A link of another server stays in the page
  Given the sign-in window of a server
  When the person pastes an invite link of another origin
  Then the page says that the invite is for another server, and sends nothing
```

Proof: E2E.

```gherkin
Scenario: GH110-AC11 The popup shows the account
  Given a browser that is signed in as "Ada"
  When the popup opens
  Then its first line has "Ada", "Options", and "Sign out"
  And "Options" opens the options page

Scenario: GH110-AC11 Sign out in the popup
  Given the popup of a signed-in browser
  When I select "Sign out"
  Then the popup says "Not signed in", and the list is empty
  And the settings are gone, and the server ended the device session

Scenario: GH110-AC11 The popup with a pasted token
  Given a browser that uses a pasted token
  When the popup opens
  Then its first line has "Signed in with an API token" and "Sign out"
```

Proof: controller and component tests, and E2E.

```gherkin
Scenario: GH110-AC12 Each client has "Sign out"
  Given a signed-in client: the extension, the desktop app, the web app, a phone, or the CLI
  When I sign out
  Then the server ends the session, and the client keeps no token
  And the token goes also when the server does not answer

Scenario: GH110-AC12 A pasted token
  Given a client that holds a pasted API token as the person pasted it
  When I sign out
  Then the client deletes the token and does not send it to the server
```

Before #110, the desktop app only deleted its token, so its device session
stayed in the device list. The phone apps said "Disconnect", and the
extension said "Turn off sync" for a pasted token. Each client now says
"Sign out". The web app has a web session, and `/auth/sign-out` ends it.

| Client | Proof |
|---|---|
| Extension | `apps/chrome_extension/test/sign_in_commands_test.dart` |
| Desktop | `apps/desktop/test/sign_out_test.dart` |
| Web | `packages/atode_server/test/integration/account_endpoint_test.dart` |
| Mobile | `apps/mobile/test/passkey_sign_in_test.dart`, `github_sign_in_test.dart` |
| CLI | `packages/atode_cli/test/cli/commands_test.dart` |

## Not in scope

- An invite together with GitHub. The web app does not have it. It changes
  who can sign up, so the owner decides.
- The recovery code and the recovery email in the window. `/recover` in the
  web app has both.
- The text "Not invited." that a client shows for `access_denied`.
- The invite form inside the phone apps. They open the same page for GitHub.
