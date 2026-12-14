# GH-53 spec: client sign-in on our own Dart server, with passkeys first

Issue: [#53](https://github.com/NakamaDevs/atode/issues/53). It replaces
[#27](https://github.com/NakamaDevs/atode/issues/27), which the owner closed.
Milestone: Chrome extension v1.
Decisions: [ADR 0002](../decisions/0002-sign-in-on-our-own-dart-server.md).
[ADR 0001](../decisions/0001-client-sign-in-build-or-buy.md) is rejected.
Token model: [#54](https://github.com/NakamaDevs/atode/issues/54). This spec
builds on it and does not define it.

Status: built on 2026-12-10. The owner answered on 2026-12-10: "#53 all
recommended". See [Owner answers](#owner-answers). The spike ran first
([record](../research/2026-12-10-passkey-spike.md)). See
[Evidence](#evidence) for what each check proved, what changed in the
build, and what the owner must still check by hand.

This file replaces `gh-27-client-sign-in.md`. The WorkOS AuthKit design is
gone. The parts of the first #27 draft that used our own server stay: the
client registry, the redirect rules, the one-time codes, and the consent
step.

## Owner decisions that this spec follows

All from 2026-12-10, on #27, #53, and #54, unless a date says otherwise.

| Decision | The owner's words |
|---|---|
| No auth vendor, no extra auth service | "I would never EVER want to use WorkOS AuthKit". On Better Auth: "I don't see anything better about it" |
| Passkeys are the default sign-in for users | "let's actually plan passkey being the default for users" |
| GitHub stays as another option for users | "I might still have github as another option on the user side though" |
| GitHub for the admin site (#13), for the owner | "github for the admin site, for myself" |
| The web app keeps its cookie; every other client gets a bearer token | "keep the HttpOnly cookie for the web app". "I really don't like cookie based auth", "specially for the mobile apps" |
| Sign in one time for each device | "what I hated the most of GoodLinks was that i had to login multiple times" (the model is #54) |
| A consent step at every client sign-in | #27, 2026-12-08, question 2 |
| The extension ID: a manifest `key`, plus a list of extra IDs | #27, 2026-12-08, question 1 |
| People who are not on a list get in with an invite link that binds their identity at the first sign-in | #27, 2026-12-09, question 2. It was for Google and Apple. This spec uses the same rule for passkeys (open question 3) |

The password fallback (Q2) and native Apple and Google sign-in on mobile
(Q4) are decided: no password, and not now. See
[Owner answers](#owner-answers).

## Goal

A person signs in to Atode with a passkey: a fingerprint, a face, or a
device PIN. No password, no GitHub account, and no token to copy. The
person does it one time for each device.

- In the web app, the passkey prompt is on the sign-in page.
- In the Chrome extension, the CLI, Alfred, the desktop app, and the local
  MCP server, "Sign in" opens a browser page. The person signs in there
  and selects Allow, and the client gets its own device session.
- On iOS and Android, the app shows the passkey sheet of the system.

"Sign in with GitHub" stays as a second button on the same pages. A pasted
`atode_` token stays as "Use a token instead". Every device shows in the
device list of the web app, and the person can revoke it there.

## Scope and non-goals

In scope:

- The spike (GH53-AC1 to AC4).
- The server as a WebAuthn relying party for `atode.nakamadevs.com`:
  registration, sign-in, and the list of passkeys of an account.
- Invite links, and one saved recovery code for each account.
- The browser hand-off for native clients: authorize, sign-in page,
  consent, one-time code with PKCE, and the exchange for a device session.
- GitHub sign-in as a second option in the hand-off and in the web app.
- The Chrome extension as the first client of the hand-off.
- The server contract for iOS and Android: the passkey routes, the allowed
  origins, and the two well-known files. The app code is
  [#22](https://github.com/NakamaDevs/atode/issues/22).
- Optional parts, each one only if the owner asks for it: the device flow
  for terminals (Part F), native Apple and Google sign-in (Part G), and a
  password (Part H).

Non-goals:

- The token model: access and refresh tokens, rotation, the idle rule, the
  sliding web session, and the migration of `atode_` tokens. That is #54.
- The remote MCP authorization (#51). The owner decides it when #51 starts.
  This spec keeps the hand-off close to OAuth 2.0, so #51 can add to it.
- The client code of the CLI (#34), Alfred (#28), the desktop app (#30),
  and the mobile app (#22). Each uses the contract of this spec.
- The admin site sign-in (#13). It keeps GitHub and its admin list. Only
  the invite screen in Part B is new there.
- Email. Atode sends no email and stores no email address.
- Passkey attestation checks. The server asks for `none`.

## Answers to the four questions on #53

### Q1. Passkeys on our own server: which library?

**Answer: our own relying-party code in the server, on two small packages.**
No package on pub.dev does all the checks of WebAuthn Level 3.

WebAuthn Level 3 is a W3C Recommendation of 2026-08-25
([webauthn-3](https://www.w3.org/TR/webauthn-3/)). Its sections 7.1 and 7.2
list the checks that a relying party "MUST" do. The candidates, read on
2026-12-10:

| Candidate | What it checks | Result |
|---|---|---|
| Serverpod passkey provider (`serverpod_auth_idp_server` 3.4.13 and 4.1.2) | It uses `passkeys_server` 1.0.0. The docs call it "experimental" ([passkey setup](https://docs.serverpod.dev/concepts/authentication/providers/passkey/setup)). From the source: it checks the challenge, the `rpIdHash` at registration, and the signature. It does not check `type`, `origin`, the UP and UV flags, the `rpIdHash` of a sign-in, or `signCount`. `register()` needs a signed-in user, so a new person cannot sign up with a passkey. No endpoint lists or deletes passkeys ([source](https://github.com/serverpod/serverpod/blob/3.4.13/modules/serverpod_auth/serverpod_auth_idp/serverpod_auth_idp_server/lib/src/providers/passkey/business/passkey_idp.dart)) | No. The missing `origin` check alone breaks the phishing protection |
| [`passkeys_server`](https://pub.dev/packages/passkeys_server) 1.0.0 (2025-09-29) | The same limits. ES256 and RS256 only. Last commit 2025-10-01 | No |
| [`fido2`](https://pub.dev/packages/fido2) 2.0.1 (2026-09-11) | It checks type, origin, flags, and counter. It needs a Rust library ("Requires Dart 3.9+, Rust 1.85+ and a platform linker"). No RS256, which Windows Hello uses | No. Not pure Dart |
| Our own code | Every step of sections 7.1 and 7.2 that applies with `none` attestation | **Yes** |

Our code needs a CBOR decoder and signature checks for ES256 and RS256.
See [Dependencies](#dependencies). The server asks for attestation `none`,
which the spec allows ("verify that None attestation is acceptable under
Relying Party policy", section 7.1). So there is no attestation format to
parse, and the code stays small: one CBOR map, one COSE key, and two
signature types.

How each client uses a passkey:

| Client | How | Origin that the server sees |
|---|---|---|
| Web app | WebAuthn in the page | `https://atode.nakamadevs.com` |
| Extension, CLI, Alfred, desktop, local MCP | The browser hand-off (Part C). The passkey prompt is in a browser page of our host | `https://atode.nakamadevs.com` |
| Android app | Credential Manager | `android:apk-key-hash:<hash>`, one for each signing certificate ([Android docs](https://developer.android.com/identity/sign-in/credential-manager)) |
| iOS app | `ASAuthorizationPlatformPublicKeyCredentialProvider` | Apple's docs do not say. A forum report shows `https://<rp id>`. GH53-AC3 checks it on a device |

A computer with no passkey of its own still works. The browser shows a QR
code, and the person confirms with the phone: "There is no additional work
needed to enable this user experience"
([Google, use cases](https://developers.google.com/identity/passkeys/use-cases)).
So the CLI on Linux needs only a browser.

### Q2. A password fallback, and recovery

**Recommendation: no password. Recovery is a second passkey, the GitHub
link, one saved recovery code, and at last a new invite from the owner.**
This is open question 1.

Facts:

- A password is the one sign-in here that a false page can steal. A
  passkey is bound to our host, and a GitHub sign-in happens at GitHub.
- NIST SP 800-63B-4 (July 2025) says that a password used alone "SHALL" be
  at least 15 characters, with a check against a blocklist of common and
  leaked passwords, and at most 100 failed attempts in a row
  ([63B](https://pages.nist.gov/800-63-4/sp800-63b.html)). So a password
  needs a blocklist file, a throttle for each account, and a change form.
- Hashing: OWASP says "Use Argon2id with a minimum configuration of 19 MiB
  of memory, an iteration count of 2, and 1 degree of parallelism"
  ([cheat sheet](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html)).
  `pointycastle` 4.0.0 has Argon2id in pure Dart. One published number is
  about 300 ms for each hash on an Intel Mac
  ([serverpod_argon2 README](https://github.com/serverpod/serverpod_argon2/blob/main/README.md)).
  Our VM has 2 vCPU, so the M9 limits must bound it.
- Recovery by email needs an SMTP sender, a stored email address for each
  account, and mail that reaches the inbox. Atode has none of these.
- Recovery without email: NIST's "saved recovery codes" have "at least 64
  bits", are "stored ... in hashed form", and after use the service
  "SHALL invalidate that recovery code and SHALL issue a new" one.
- Passkeys already have a recovery path of their own. iCloud Keychain and
  Google Password Manager sync them to the person's other devices. Google
  advises "a recovery method" at sign-up and several passkeys for each
  account
  ([user journeys](https://developers.google.com/identity/passkeys/ux/user-journeys)).

Part H has the password criteria. They are out unless the owner chooses
them.

### Q3. The Serverpod auth module, or our own code?

**Recommendation: our own code now. Look at the module again when its
passkey provider is no longer experimental.**

Corrections to the facts on #53: the new module is not only in Serverpod 4.
`serverpod_auth_idp_server` 3.4.13 exists, with the same passkey code as
4.1.2. So the module does not force the upgrade to 4.

| | Serverpod auth module | Our own code (M8 plus this spec) |
|---|---|---|
| Passkeys | Experimental. It misses the checks of Q1, has no sign-up, and no list or delete | All checks. Sign-up from an invite |
| GitHub, Google, Apple, email | Built in. Email needs our own sender | GitHub is done (M8). Apple and Google are Part G |
| Hand-off to the extension and to loopback clients | Not there. Its clients are Flutter, or plain Dart with `ClientAuthSessionManager`. The docs name no extension and no Jaspr client | Part C |
| Allowlist | `onBeforeAuthUserCreated` gets only the scopes and a blocked flag, not the identity ([source](https://github.com/serverpod/serverpod/blob/3.4.13/modules/serverpod_auth/serverpod_auth_core/serverpod_auth_core_server/lib/src/auth_user/business/auth_users_config.dart)). We would wrap each endpoint | `ATODE_ALLOWED_GITHUB_IDS` and invites |
| Tokens | JWT with refresh: a revoke "Takes effect when the short-lived access token expires". Or server sessions: "Immediate", stored hashed, with an inactivity timeout, but no rotation ([token managers](https://docs.serverpod.dev/concepts/authentication/token-managers/managing-tokens)) | #54: opaque tokens in our tables. The owner asked for no JWT |
| Tables | About 20 new `serverpod_auth_*` tables. Our `account` would point to its `auth_user`. Our `client` and `api_token` would map to its session rows, with the label in a callback | 5 new tables |

What the module would save: the provider code for Google, Apple, and email.
The owner leans away from those. What it would cost: a second user model
beside M8, wrapped endpoints for the allowlist, and our own code anyway for
passkeys, the hand-off, and the device list.

If the owner wants Serverpod 4 for other reasons, its guide asks for Dart
3.12.2 and Postgres 16 or later
([upgrade guide](https://docs.serverpod.dev/upgrading/upgrade-to-four)). The
newest version that is 7 days old is 4.1.2 (2026-11-14). One point to check
first: pub.dev shows the license tag `sspl-1.0` on `serverpod` 4.2.0, and
the `LICENSE` file in the tags is BSD. We did not examine this difference.

### Q4. Which sign-in methods stay?

| Method | Plan |
|---|---|
| Passkey | The default, on every client |
| GitHub | A second option for users (M8, extended to the hand-off). Also the admin site |
| Pasted `atode_` token | Stays, for scripts and as a fallback. #54 decides its life |
| Native Apple and Google on mobile | **Recommendation: not now.** Open question 2 |
| Password | **Recommendation: no.** Open question 1 |

Why not Apple and Google now:

- A passkey on an iPhone is kept and synced by iCloud Keychain, and on
  Android by Google Password Manager. So the person already signs in with
  the Apple or Google account of the phone, with one touch, and Atode gets
  no email address and no provider identity.
- Sign in with Apple adds duties. Apple says that apps "should use the
  Sign in with Apple REST API to revoke user tokens" when an account is
  deleted
  ([account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/)).
  That call needs a client secret from an Apple key, and a code that lives
  5 minutes
  ([TN3194](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple)).
- Each provider adds an owner step: an Apple Services setup, and a Google
  Cloud project with a Web client ID.

Part G has the criteria for the ID token checks, ready for a later yes.

## Research

Primary sources, read on 2026-12-10. The answers above carry their own
links. The other facts that the design uses:

**WebAuthn Level 3** ([webauthn-3](https://www.w3.org/TR/webauthn-3/)):

- Registration (section 7.1) and sign-in (section 7.2): check `type`
  (`webauthn.create` or `webauthn.get`), the challenge, that the origin "is
  an origin expected by the Relying Party", the `rpIdHash`, the UP flag,
  the UV flag when required, "If the BE bit ... is not set, verify that the
  BS bit is not set", the `alg`, the signature at sign-in, and `signCount`.
- "Challenges SHOULD therefore be at least 16 bytes long" (section 13.4.3).
- The RP ID may be the host of the page or a registrable suffix of it. "The
  Relying Party MUST validate the origin member of the client data"
  (section 13.4.9). A list of allowed origins is a stated method.
- Relying parties "SHOULD include at least" the algorithms -8 (EdDSA), -7
  (ES256), and -257 (RS256).
- A counter that does not grow "is a signal, but not proof, that the
  authenticator may be cloned". Synced passkeys send 0.

**The extension and WebAuthn.** From Chrome 122, an extension page can use
the RP ID of a site for which it has host permissions, and "the origin ...
on the client data json will match the extension origin, and not the site"
([Chrome team, W3C list, 2023-12-13](https://lists.w3.org/Archives/Public/public-webauthn/2023Dec/0078.html);
[MDN](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Use_the_web_authn_api)).
We found no page on developer.chrome.com that says it. This is the
fallback of GH53-AC1.

**Chrome `chrome.identity`**
([identity](https://developer.chrome.com/docs/extensions/reference/api/identity)):
`launchWebAuthFlow` opens a web view. When a page redirects to
`https://<app-id>.chromiumapp.org/*`, "the window will close, and the final
redirect URL will be passed" to the extension. It needs the `identity`
permission. The manifest `key` keeps one extension ID
([key](https://developer.chrome.com/docs/extensions/reference/manifest/key)).

**Native apps.**

- iOS needs an associated domain with the `webcredentials` service, and
  the file `https://<domain>/.well-known/apple-app-site-association` with
  `{"webcredentials": {"apps": ["<team id>.<bundle id>"]}}`, served "with
  no redirects". Apple's CDN reads it "within 24 hours", and "There is no
  direct CDN invalidation option"
  ([associated domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains),
  [TN3155](https://developer.apple.com/documentation/technotes/tn3155-debugging-universal-links)).
- Android needs `https://<domain>/.well-known/assetlinks.json` with the
  relation `delegate_permission/common.get_login_creds`, the package name,
  and the SHA-256 of each signing certificate. "Verification fails if the
  response has a `301` or `302` HTTP redirect or a non-JSON `Content-Type`"
  ([prerequisites](https://developer.android.com/identity/credential-manager/prerequisites)).
- Flutter: [`passkeys`](https://pub.dev/packages/passkeys) 2.24.2
  (corbado.com, 2026-11-15) has Android, iOS, macOS, Windows, and Web. No
  package has Linux. #22 and #30 choose.

**The hand-off** (unchanged from the first #27 draft):

- RFC 8252 ([rfc8252](https://www.rfc-editor.org/rfc/rfc8252)): the server
  "MUST allow any port to be specified at the time of the request for
  loopback IP redirect URIs" (section 7.3). `localhost` "is NOT
  RECOMMENDED" (section 8.3). The redirect must match "exactly ... except
  for the port" (section 8.4). The server "SHOULD NOT process authorization
  requests automatically without user consent" (section 8.6).
- RFC 9700 ([rfc9700](https://www.rfc-editor.org/rfc/rfc9700)): "Public
  clients MUST use PKCE", and "S256 is the only such method" (section
  2.1.1). Codes "MUST be invalidated ... after their first use" (section
  4.2.4).
- RFC 7636 ([rfc7636](https://www.rfc-editor.org/rfc/rfc7636)): the
  verifier is 43 to 128 characters. The challenge is
  `BASE64URL(SHA256(verifier))`.
- RFC 8628 ([rfc8628](https://www.rfc-editor.org/rfc/rfc8628)), the device
  flow, for Part F.

**GitHub OAuth Apps**
([docs](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps)):
"You can enter up to 10 callback URLs". The code expires after 10 minutes.
PKCE takes `S256` only. The clients never talk to GitHub, so the "Atode"
app keeps its callbacks on our host.

## Sign-in at a glance

```text
Web app            passkey in the page, or GitHub (M8)      -> web session cookie
Extension, CLI,    browser hand-off: /oauth/authorize       -> one-time code
Alfred, desktop,     sign-in page: passkey or GitHub        -> POST /oauth/token
local MCP            consent: Allow or Deny                 -> device session (#54)
iOS, Android       passkey sheet of the system              -> device session (#54)
                     POST /auth/passkey/sign-in
Any client         pasted atode_ token                      -> as today
```

"Device session" means what #54 defines for one device: today an `atode_`
token on an M8 client. Every route that issues one returns it in a
response body, never in a URL.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.
Server tests run the real server against Postgres. Passkey tests use a
software authenticator in the test code: it makes the keys, the
`clientDataJSON`, and the authenticator data. So no test needs a real
device. The test levels are: unit, integration (server over HTTP), E2E
(local stack with Chrome), deployed (smoke), and manual.

### Part A. Spike (first; no product code on `main`)

The spike writes `docs/research/<date>-passkey-spike.md` with each result.
It uses a test page and a test extension on the local stack, and a
development build for the phones.

```gherkin
Scenario: GH53-AC1 Check the extension passkey window
  Given a page on our host calls navigator.credentials.get
  When the test extension opens it through launchWebAuthFlow on macOS
  Then the record says whether Chrome shows the passkey prompt in that window
  And if Chrome shows no prompt, the spike tests WebAuthn on the options page
  And that test uses our RP ID on Chrome 122 or later
  And the fallback needs permission for our host and the server must allow chrome-extension://<id>
  And the result determines GH53-AC31
```

Proof: manual, recorded, with screenshots.

```gherkin
Scenario: GH53-AC2 Verify the software authenticator independently
  Given the test authenticator produced a response
  When the spike checks it with a maintained relying-party library in another language
  Then that independent WebAuthn check accepts it
```

Proof: spike record.

```gherkin
Scenario: GH53-AC3 Record native phone origins
  Given a development build uses the passkeys package
  And it has the associated domain in developer mode and a test assetlinks.json
  When the tester creates a passkey on an iPhone and an Android phone
  Then the record includes each exact clientDataJSON origin and each key's COSE algorithm
```

Proof: manual on real devices. This needs
the owner's phones and the Apple team, so the owner can move it to #22.
The owner moved it on 2026-12-10. It is now GH22-AC1 in
[gh-22-mobile-sign-in.md](gh-22-mobile-sign-in.md).

```gherkin
Scenario: GH53-AC4 Verify real authenticators
  Given the spike server implements sections 7.1 and 7.2
  And I have Chrome on macOS with iCloud Keychain and Chrome with Google Password Manager
  And the provider list includes a security key or Windows Hello if the owner has one
  When I register and sign in with each provider
  Then each provider passes and the record lists its algorithm, flags and counter
```

Proof: manual, recorded.

### Part B. Passkeys, invites, and recovery (server and web app)

```gherkin
Scenario: GH53-AC5 Issue registration options
  Given a client has a valid invite or web session
  When it requests registration options
  Then the response has a fresh 32-byte random challenge and rp.id equal to the configured RP ID
  And it includes the account's user handle
  And for an invite the challenge keeps a new handle until account creation
  And pubKeyCredParams includes -7 and -257
  And the options set attestation: "none", residentKey: "required" and userVerification: "required"
  And excludeCredentials lists the account's passkeys

Scenario: GH53-AC5 Require authorization for registration
  Given the client has neither an invite nor a session
  When it asks for registration options
  Then the request fails without storing anything
```

Proof: integration.

```gherkin
Scenario: GH53-AC6 Check the registration ceremony
  Given a client sends a registration answer
  When the server validates the ceremony
  Then it requires type webauthn.create and a known unused challenge at most 5 minutes old
  And it requires an allowed origin, no true crossOrigin and the correct rpIdHash
  And UP and UV must be set and BS requires BE
  And failure of any check rejects registration and stores no passkey

Scenario: GH53-AC6 Check the registration credential
  Given the registration ceremony checks pass
  When the server validates the credential
  Then alg must be -7 or -257 and match the key
  And the attestation format must be none
  And the credential ID must be unused and at most 1023 bytes
  And no bytes may follow the CBOR item
  And the server stores a correct passkey and stores nothing on any failure
```

Proof: unit for each case, and one integration test.

```gherkin
Scenario: GH53-AC7 Validate passkey sign-in
  Given a client submits a sign-in answer
  When the server checks it
  Then it requires type webauthn.get and the correct unused, unexpired challenge
  And the origin must be allowed and rpIdHash must be correct
  And UP and UV must be set, BS requires BE and BE must match its stored value
  And the credential must be known and belong to the user handle
  And the signature must match the stored key
  And a failure of any check refuses sign-in and counts once toward the M9 failure limit
```

Proof: unit for each case, and one integration test.

```gherkin
Scenario: GH53-AC8 Reject a non-increasing positive counter
  Given the stored passkey counter is above 0
  When a sign-in provides an equal or lower counter
  Then the server refuses sign-in and logs one line with the passkey row ID

Scenario: GH53-AC8 Accept an authenticator without a counter
  Given the stored counter is 0
  When a valid sign-in also sends 0
  Then the sign-in passes
```

Proof: unit.

```gherkin
Scenario: GH53-AC9 Bind challenges to a single use and purpose
  Given the server creates a challenge
  When a client uses it
  Then the database holds only its SHA-256 and it works once within 5 minutes
  And registration and sign-in challenges cannot substitute for each other
```

Proof: integration with a fake clock.

```gherkin
Scenario: GH53-AC10 Validate passkey origins on startup
  Given the server reads ATODE_PASSKEY_ORIGINS
  When the server starts
  Then it always includes the public origin
  And it allows android:apk-key-hash: with 43 base64url characters
  And it allows chrome-extension:// with a 32-letter ID and refuses all other formats
  And a bad entry stops startup and the error names the variable
```

Proof: unit.

```gherkin
Scenario: GH53-AC11 Accept an invitation once
  Given a person without an account has a valid invite
  When they open /invite#<code> and register a passkey with a display name
  Then the server creates the account and passkey in one transaction
  And it marks the invite used and signs the person in
  And two requests using one code create only one account

Scenario: GH53-AC11 Explain a rejected invitation
  Given the invite code is unknown, used or expired
  When a person opens the invite
  Then the page shows "This invite does not work" and the server stores nothing
```

Proof: integration.

```gherkin
Scenario: GH53-AC12 Issue invitations from the admin site
  Given an admin uses the #13 site
  When the admin creates an invitation with a note
  Then the page shows the link once and the database holds only the code's SHA-256
  And the list shows the note, creation time, end time after 7 days and state without the code

Scenario: GH53-AC12 Cancel only unused invitations
  Given the admin site lists an invitation
  When an admin cancels it
  Then an unused invitation becomes cancelled
  And a used or cancelled invitation returns 409 without a change or log line
```

Proof: integration on the admin port.

```gherkin
Scenario: GH53-AC13 Restrict an admin recovery invite
  Given the admin site has an existing account
  When an admin creates a recovery invite for it
  Then that link permits one new passkey on that account alone
```

Proof: integration.

```gherkin
Scenario: GH53-AC14 Prefer passkeys on the web
  Given I open the web sign-in page
  When I view the options and sign in with a passkey
  Then "Sign in with a passkey" comes before "Sign in with GitHub"
  And the server sets the M8 session cookie with the #54 lifetime
  And the page never holds a token
```

Proof: integration, and E2E with a virtual
authenticator of Chrome.

```gherkin
Scenario: GH53-AC15 Manage passkeys without exposing credentials
  Given I have a web session
  When I open the account page
  Then each passkey shows its label, creation date, last use date and "synced" or "this device only"
  And I can add, rename and delete passkeys
  And I cannot delete the last passkey without a linked GitHub account
  And no response includes a public key or credential ID
```

Proof: integration, and a unit test of the view.

```gherkin
Scenario: GH53-AC16 Add GitHub to a passkey account
  Given I have a web session from a passkey
  When I select "Add GitHub sign-in" and complete the GitHub flow
  Then the existing account gains that GitHub user ID without needing the GitHub allowlist
  And if another account has the ID, nothing changes and the page explains why
```

Proof: integration with the stub GitHub.

```gherkin
Scenario: GH53-AC17 Show a recovery code once
  Given the server creates a new account
  When it issues the recovery code
  Then it shows 20 characters from a 32-character alphabet in groups of 5, giving 100 bits
  And it displays the code once and stores only a hash

Scenario: GH53-AC17 Rotate the recovery code
  Given a person has a recovery code
  When they use it on the recovery page
  Then a valid code allows one new passkey and the page replaces the spent code with a new one
  And a wrong code counts toward the M9 failure limit
  And generating a new code in the web app also ends the old code
```

Proof: integration.

```gherkin
Scenario: GH53-AC18 Serve app associations directly
  Given the server reads ATODE_IOS_APP_IDS and ATODE_ANDROID_APPS
  When a client requests /.well-known/apple-app-site-association or /.well-known/assetlinks.json
  Then a configured route returns 200 with Content-Type: application/json and the documented content
  And an empty variable gives 404 on its route
  And neither route redirects, including on the old host (#31)
```

Proof: integration.

### Part C. The browser hand-off (server)

```gherkin
Scenario: GH53-AC19 Validate each redirect against the client registry
  Given the registry knows the client kind
  When it checks a redirect URI
  Then the extension accepts https://<allowed id>.chromiumapp.org/oauth
  And loopback clients accept http://127.0.0.1:49152/callback and http://[::1]:8080/callback
  And a different extension ID or path, a trailing slash and localhost fail
  And an extension client cannot use a loopback URI
  And missing ports, ports 0 and 65536, leading zeros, queries, fragments and user info fail

Scenario: GH53-AC19 Reject invalid registry settings
  Given ATODE_EXTENSION_IDS contains a bad entry
  When the server starts
  Then startup fails
```

Proof: unit.

```gherkin
Scenario: GH53-AC20 Reject an unknown redirect target
  Given the client_id is unknown or the redirect URI is outside the registry
  When the server handles /oauth/authorize
  Then it returns an HTML page with status 400 and never redirects

Scenario: GH53-AC20 Return authorization errors to a trusted redirect
  Given the redirect URI is allowed
  When state or code_challenge is missing, the method differs from S256 or response_type differs from code
  Then the server redirects with the RFC 6749 error and state and stores nothing
```

Proof: integration.

```gherkin
Scenario: GH53-AC21 Confirm every client sign-in
  Given the authorization request is valid, even if the browser has a web session
  When the server opens the sign-in page
  Then it stores a pending request and sets the flow cookie
  And the page shows client kind, label and redirect host as "127.0.0.1 port N" or the extension ID
  And it offers "Allow with a passkey" first, then "Sign in with GitHub" and "Deny"
  And each client sign-in checks the person again
```

Proof: integration.

```gherkin
Scenario: GH53-AC22 Authorize with one passkey prompt
  Given a client awaits authorization on the sign-in page
  When the person completes the passkey prompt
  Then the server checks GH53-AC7 and binds the account to the pending request
  And it redirects to redirect_uri?code=…&state=…&iss=<public origin>
  And the prompt provides consent without another step or a web session
```

Proof: integration.

```gherkin
Scenario: GH53-AC23 Confirm a GitHub authorization
  Given a person is on the sign-in page
  When they select GitHub
  Then the M8 flow returns to a consent page with Allow and Deny
  And Allow requires the flow cookie, form value and an Origin equal to the public origin

Scenario: GH53-AC23 Refuse an uninvited GitHub account
  Given a GitHub user has no account and is absent from ATODE_ALLOWED_GITHUB_IDS
  When they request authorization through GitHub
  Then the result contains error=access_denied and the server stores nothing
```

Proof: integration with the stub GitHub.

```gherkin
Scenario: GH53-AC24 End a denied request
  Given a pending authorization is active
  When the person selects Deny
  Then the server redirects with error=access_denied and ends the request

Scenario: GH53-AC24 End an expired request
  Given a pending request is older than 10 minutes
  When the client tries any step
  Then the server returns 400 and ends the request
```

Proof: integration with a fake clock.

```gherkin
Scenario: GH53-AC25 Issue a device session for an authorization code
  Given the code has the right code_verifier, redirect_uri and client_id
  When the client posts it to /oauth/token
  Then it receives a #54 device session for the requested client label and kind
  And the response includes the account's display name
  And the response has Cache-Control: no-store

Scenario: GH53-AC25 Reject an invalid exchange
  Given the verifier, redirect or client is wrong or more than 60 seconds have passed
  When a client posts the code to /oauth/token
  Then it gets invalid_grant and the code stops working
```

Proof: integration with a fake clock.

```gherkin
Scenario: GH53-AC26 Reject a repeated exchange
  Given a client already exchanged a code
  When it posts that code again
  Then the exchange fails with invalid_grant
  And the server revokes the device from the first exchange
  And a later sign-in with the same installation ID protects that new session from the replay
```

Proof: integration.

```gherkin
Scenario: GH53-AC27 Reuse a device row for the same installation
  Given a client has installation ID X
  When the same installation signs in again
  Then the server reuses the client row and ends its older tokens
  And a different or missing installation ID creates a new client
  And the device list shows kind, label, creation, last use and sign-in method
```

Proof: integration.

```gherkin
Scenario: GH53-AC28 Revoke a device through the endpoint
  Given a client has a device session
  When it posts the session to /oauth/revoke
  Then the client and all its tokens end and the response is 200
  And an unknown token also gets 200

Scenario: GH53-AC28 Revoke from the web app
  Given a device is active
  When I choose "Revoke" in the web app
  Then the device's next call fails immediately
```

Proof: integration.

```gherkin
Scenario: GH53-AC29 Count failed sign-ins and exchanges
  Given one address exceeds the M9 failure limit
  And failures include failed exchanges, passkey failures and wrong recovery or invite codes
  When the next request arrives
  Then the server returns 429 with Retry-After

Scenario: GH53-AC29 Limit live pending requests
  Given one address has 5 live pending requests
  When a sixth authorization would add a request
  Then it gets 429
  And a new authorization in the same browser ends that browser's previous request

Scenario: GH53-AC29 Reject non-page authorization requests
  Given Sec-Fetch-Dest is not document
  When the server receives an authorize request
  Then it returns 400 without creating a pending request
```

Proof: integration with a fake clock.

```gherkin
Scenario: GH53-AC30 Keep secrets out of storage and logs
  Given a test covers registration, client authorization and recovery
  When it inspects the database, logs, every Location header and every request line
  Then no table stores cleartext tokens, codes, verifiers, challenges or cookie keys
  And this includes invite and recovery codes
  And the server log contains none of these values and no state
  And no URL contains a device token
```

Proof: integration that searches the rows, the log, and the
URLs.

### Part D. The Chrome extension

Whether you sign in through the browser or paste a token, the extension
keeps [one library per Chrome profile](m5-extension-sync.md#one-library-per-chrome-profile).
Signing out keeps the local links.

```gherkin
Scenario: GH53-AC31 Start extension sign-in
  Given Options has no settings
  When I select "Sign in"
  Then the page offers "Sign in" first and "Use a token instead" second
  And the extension makes a verifier and state and starts the flow chosen by GH53-AC1

Scenario: GH53-AC31 Handle a rejected extension callback
  Given the returned URL has a wrong state, wrong iss or an error
  When the extension handles the URL
  Then it saves nothing and shows "Sign-in failed" or "Not invited" for access_denied
```

Proof: unit with a fake `chrome.identity`.

```gherkin
Scenario: GH53-AC32 Display the signed-in extension account
  Given the extension completed the exchange
  When I open Options
  Then the extension stores the #54 device session
  And Options shows "Signed in as <name> (Chrome on macOS)" and "Sign out"
  And no page shows a token

Scenario: GH53-AC32 Sign out of the extension
  Given the extension has a device session
  When I choose "Sign out"
  Then the extension calls /oauth/revoke and clears the settings
```

Proof: unit.

### Part E. End to end and deployed

```gherkin
Scenario: GH53-AC33 Sign in through a passkey invite
  Given the local stack issued an invite through admin routes
  And Chrome uses a virtual authenticator through the WebAuthn commands of the DevTools protocol
  When a new person opens the invite, registers a passkey and later signs in
  Then the web app shows that person's links page and an empty device list
```

Proof: E2E (puppeteer-dart), synthetic data.

```gherkin
Scenario: GH53-AC34 Sync from the signed-in extension
  Given a fresh extension has a fixed key and the local stack uses a virtual authenticator
  When I choose "Sign in", allow with a passkey and save a page
  Then the page syncs and the web app lists "Chrome on <OS>"
  And sign-out revokes the device and no page DOM or URL contains a token
  And the same run with the GitHub stub instead of a passkey also passes
```

Proof: E2E. If the virtual authenticator does not work in the hand-off
window, the record says so, and this criterion uses the GitHub path plus the
manual check of GH53-AC1.

```gherkin
Scenario: GH53-AC35 Keep token sign-in available
  Given the extension is freshly installed
  When I paste a token from the web app
  Then the extension syncs as before
```

Proof: the M5 E2E, unchanged.

```gherkin
Scenario: GH53-AC36 Smoke test the deployed sign-in endpoints
  Given the server is deployed
  When I run mise run smoke
  Then /.well-known/oauth-authorization-server returns the deployed origin as issuer
  And an authorize request with an unknown client_id returns 400 and a false passkey answer fails

Scenario: GH53-AC36 Verify real devices in production
  Given the owner created an invite and registered a passkey on the Mac
  When the owner signs in from the packed extension and on a second device using the phone's QR code
  Then both devices appear in the list
```

Proof: smoke output, and a manual record with no token, code, or
cookie.

### Part F. Optional: the device flow for terminals

Only if the owner asks for it. It is for a terminal with no browser, such
as an SSH session. The loopback hand-off covers every other case.

```gherkin
Scenario: GH53-AC37 Issue a device code
  Given the client kind supports loopback
  When it sends POST /oauth/device_authorization
  Then device_code uses 32 random bytes and user_code uses 8 characters from a 20-letter alphabet
  And verification_uri is <public origin>/device, expires_in is 600 and interval is 5
  And the database stores only hashes
```

Proof: integration.

```gherkin
Scenario: GH53-AC38 Enter the device code on the page
  Given a person opens /device
  When they enter the code
  Then the page shows the client kind
  And it says "Only continue if you started this sign-in on your own computer"
  And the GH53-AC21 sign-in page follows
  And the server permits at most 5 wrong codes per address in 10 minutes
  And the page never reads a code from the URL
```

Proof: integration.

```gherkin
Scenario: GH53-AC39 Poll a device grant
  Given a client has a device grant
  When it polls /oauth/token
  Then the result can be authorization_pending, access_denied, expired_token or one device session
  And an early poll gets slow_down
  And the server issues that session only once
```

Proof: integration with a fake clock.

### Part G. Optional: native Apple and Google sign-in on mobile

Only if the owner answers yes to open question 2. The app gets an ID token
from the system kit and posts it one time to `POST /auth/native/sign-in`.

```gherkin
Scenario: GH53-AC40 Require a fresh native nonce
  Given a client sends POST /auth/native/nonce
  When the server issues a nonce
  Then it returns 32 random bytes as base64url and stores the SHA-256 for 5 minutes

Scenario: GH53-AC40 Consume the nonce once
  Given the server receives an ID token
  When it checks the nonce claim
  Then a matching unused nonce ends on use
  And a missing, unknown or used nonce causes refusal
```

Proof: integration.

```gherkin
Scenario: GH53-AC41 Check the issuer's signing key
  Given a client presents an ID token
  When the server checks its signature
  Then it accepts only alg RS256 and selects kid from the issuer's cached key set
  And it never reads a key or URL from the token header
  And none, HS256 and an unknown kid fail
```

Proof: unit with test keys.

```gherkin
Scenario: GH53-AC42 Cache issuer keys within limits
  Given Apple publishes keys at https://appleid.apple.com/auth/keys
  And Google publishes keys at https://www.googleapis.com/oauth2/v3/certs
  When the server refreshes a key set
  Then it caches the response for max-age bounded by 5 minutes and 24 hours
  And an unknown kid triggers one new fetch at most once per minute per issuer
  And cached keys still work after a failed fetch
  And each fetch has a 10-second limit, a 64 KiB limit and follows no redirect
```

Proof: integration with a stub key server and a fake clock.

```gherkin
Scenario: GH53-AC43 Validate the native identity claims
  Given the server has a signed token
  When it checks the claims
  Then Apple requires iss https://appleid.apple.com
  And Google requires iss accounts.google.com or https://accounts.google.com
  And aud must match a bundle ID in ATODE_APPLE_AUDIENCES or a web client ID in ATODE_GOOGLE_AUDIENCES
  And exp must be in the future with 60 seconds of leeway
  And any failed check rejects the token
```

Proof: unit for each claim.

```gherkin
Scenario: GH53-AC44 Identify an account by provider and subject
  Given the client has a valid token
  When the server looks up the identity
  Then it matches only (provider, sub) and never email
  And email is for display only
  And the server recognizes Apple relay is_private_email as a string or Boolean

Scenario: GH53-AC44 Bind a new identity only with permission
  Given no identity matches the valid token
  When the server checks the supplied invitation or link code
  Then a valid invite binds the identity to a new account
  And a link code from the web app binds it to an existing account
  And without either it returns "not invited" and stores nothing
```

Proof: integration.

```gherkin
Scenario: GH53-AC45 Report a native sign-in
  Given the identity belongs to an account
  When the user signs in
  Then the response contains one #54 device session
  And the device list shows "Apple" or "Google" as the method
```

Proof: integration.

### Part H. Optional: a password

Only if the owner chooses option (b) of open question 1.

```gherkin
Scenario: GH53-AC46 Validate and hash a new password
  Given a person has a web session
  When they set a username and password
  Then it explains and rejects passwords under 15 characters, over 128 or on the blocklist
  And it stores an Argon2id hash in PHC format for an accepted password
  And the parameters are m=19456, t=2, p=1 with 16 random bytes of salt
```

Proof: unit and integration.

```gherkin
Scenario: GH53-AC47 Authenticate a password with bounded work
  Given the sign-in page accepts a username and password
  When the person submits them
  Then a correct pair signs in and a wrong pair gives one generic error
  And each failure counts toward M9
  And 10 consecutive failures pause password sign-in for that account for 15 minutes
  And passkeys still work
  And at most 2 hashes run concurrently and additional requests get 429
```

Proof: integration with a fake clock.

## End outputs

- `docs/research/<date>-passkey-spike.md`.
- The next `server-v`, `web-v`, `chrome-extension-v`, `cli-v`, and `mcp-v`
  releases, each with changelog lines and `evidence/<tag>/`. The admin app
  has its lines under `Unreleased`: its first release belongs to #13.
- `docs/client-sign-in.md` for the authors of #22, #28, #30, #34, and the
  local MCP server: the registry, the hand-off parameters, the passkey
  routes for apps, and an example exchange.
- `docs/passkeys.md` for people: how to add a passkey, how the phone signs
  in a computer, the recovery code, and what to do with no device left.
- This spec, with an Evidence section.
- Evidence files: the test, E2E, and smoke output; screenshots of the
  sign-in page, the hand-off page, and the passkey list; the manual
  records. Never a token, a code, a cookie, an invite, or a recovery code.

## Validation plan

1. The spike (GH53-AC1 to AC4). Its result fixes the extension path and
   the phone origins before product code.
2. Tests that fail first, in this order:
   1. Unit: the CBOR and COSE reader with fixed byte vectors; each check of
      GH53-AC6 to AC8, one test for each refusal; the origin list (AC10);
      the registry (AC19).
   2. Integration: challenges (AC9), sign-up and invites (AC11 to AC13),
      the web sign-in (AC14), passkey management (AC15, AC16), recovery
      (AC17), the well-known files (AC18), the hand-off (AC20 to AC28),
      limits (AC29), and the search for secrets (AC30).
   3. Extension unit tests (AC31, AC32).
3. E2E with the virtual authenticator (AC33 to AC35).
4. `mise run deploy && mise run smoke && mise run e2e:deployed`, then the
   owner's manual run (AC36).

Not automatic: real authenticators and the QR flow (AC4, AC36), phones
(AC3), and Chrome on Linux and Windows.

The order with #54: #54 lands its token model first, or both land behind
one interface, `issueDeviceSession(account, client)`. This spec calls only
that.

## Design notes

### The relying party

- RP ID: `ATODE_PASSKEY_RP_ID`, default the host of the public origin
  (`atode.nakamadevs.com` after #31). **A change of the RP ID ends every
  passkey.** So passkeys ship only on the final host.
- RP name: `Atode`. User handle: 32 random bytes for each account, stored
  on the account. It is not the account ID and holds no personal data.
- `user.name` and `user.displayName`: the display name that the person
  types at sign-up (1 to 64 characters). It is a label in the passkey
  picker, not an identifier. Two accounts can have the same one.
- Options: `residentKey: required`, `userVerification: required`,
  `attestation: none`, algorithms -7 and -257, timeout 5 minutes. Sign-in
  sends an empty `allowCredentials`, so the person types no name.
- EdDSA (-8) is not in the first release: `pointycastle` has no Ed25519,
  and the passkey providers of Apple, Google, and Windows use ES256 or
  RS256. A security key that has only EdDSA cannot register. The spike
  (GH53-AC4) records what real devices send.
- The counter: synced passkeys send 0. A counter that goes back is
  refused (GH53-AC8); the spec lets the relying party choose.
- The reader accepts only what it needs: one CBOR map with `fmt`,
  `attStmt`, and `authData`; a COSE key of type EC2 with P-256, or RSA with
  at least 2048 bits. It refuses unknown types, and bytes after the item.

### Routes

All on the public API port, in the M8 middleware position. Every answer
sets `Cache-Control: no-store`. No route logs a parameter value.

| Route | Who calls it | Purpose |
|---|---|---|
| `POST /auth/passkey/options` | page, app | A challenge for `register` or `sign-in` |
| `POST /auth/passkey/register` | page, app | Checks a registration (invite, recovery code, or web session) |
| `POST /auth/passkey/sign-in` | page, app | Checks a sign-in. A page gets the web session cookie, or the hand-off continues. An app gets a device session |
| `GET /invite`, `GET /recover` | browser | Static pages of the web app. The code is in the fragment, or typed |
| `GET /.well-known/oauth-authorization-server` | clients | RFC 8414 metadata: issuer, endpoints, `S256` |
| `GET /oauth/authorize` | browser, from a client | Starts the hand-off |
| `POST /oauth/consent` | browser | Allow or Deny after GitHub |
| `POST /oauth/token` | client | Code plus verifier for a device session |
| `POST /oauth/revoke` | client | Sign out (RFC 7009) |
| `GET /.well-known/apple-app-site-association`, `/.well-known/assetlinks.json` | Apple, Google | Bind the apps to the host |

An app says which platform it is in `POST /auth/passkey/sign-in`, with its
client kind, label, and installation ID. The server gives a device session
in the body only when the origin of the `clientDataJSON` is an app origin
on the list. A browser origin never gets a token from this route.

### The client registry

| `client_id` | Issue | Redirect patterns | Default label |
|---|---|---|---|
| `atode-chrome-extension` | #53 | `https://<id>.chromiumapp.org/oauth`, `<id>` from the manifest `key` or `ATODE_EXTENSION_IDS` | `Chrome on <OS>` |
| `atode-cli` | #34 | `http://127.0.0.1:{port}/callback`, `http://[::1]:{port}/callback` | `CLI on <OS>` |
| `atode-alfred` | #28 | as `atode-cli` | `Alfred on macOS` |
| `atode-desktop` | #30 | as `atode-cli` | `Desktop on <OS>` |
| `atode-mcp-local` | #29 | as `atode-cli` | `MCP on <OS>` |
| `atode-ios`, `atode-android` | #22 | none: the apps use the passkey routes | `<Phone> app` |

Rules: an exact match of the whole redirect URI. For loopback entries
only, `{port}` is 1 to 65535 with no leading zero, and the host is the
literal `127.0.0.1` or `[::1]`. No query, fragment, or user info. The CLI,
the local MCP server, and Alfred can share one profile (#34), so one
sign-in can serve the three; #54 sets how they share a session.

### Codes, cookies, and what is in a URL

- One-time code: 32 random bytes, base64url. The server stores the
  SHA-256. It lives 60 seconds and works one time. It is bound to the
  client kind, the exact redirect URI, the challenge, the account, the
  label, and the installation ID. It is in a redirect URL, as OAuth needs.
  It is useless without the verifier, which never leaves the client.
- The flow cookie `atode_authz` (HttpOnly, Secure, SameSite=Lax, path
  `/`, 10 minutes) ties the browser to one pending request. The first
  text of this spec said path `/oauth`. The passkey routes
  (`/auth/passkey/*`) and the GitHub step (`/auth/github/*`) of a hand-off
  need the cookie too, so the path is `/`. It is not
  a session and gives no access. The M8 `atode_oauth` cookie does the same
  for the GitHub step. The owner's rule is about sign-in state for native
  clients; these two cookies live only in the browser, for one sign-in.
- Invite and recovery codes: in the URL fragment or typed, so they are in
  no request line and no proxy log. The page posts them in a body.
- A device token: only in a response body and an `Authorization` header.

### Data

New tables, all server only:

- `passkey`: account, credential ID (unique), COSE public key, algorithm,
  counter, backup eligible, backup state, transports, label, created at,
  last used at.
- `auth_challenge`: SHA-256 of the challenge (unique), purpose, account
  (when known), pending request (when in a hand-off), created at.
- `invite`: SHA-256 of the code (unique), note, account (only for a
  recovery invite), made by, created at, ends at, used at.
- `recovery_code`: account (unique), hash, created at.
- `authorization_request`: as in the first #27 draft: the SHA-256 of the
  cookie key, client kind, redirect URI, `state`, challenge, label,
  installation ID, account (null until sign-in), the form value hash, the
  code hash, the times, and the issued client.

Changes: `account` gets `userHandle` (unique) and `displayName`.
`githubUserId` stays, and stays optional. `client` gets `kind`,
`installationId`, and `method` (`passkey`, `github`, `token`, later
`apple`, `google`, `password`). A cleanup step deletes old challenges,
requests, and used invites after one day, in the same job as #54. A challenge goes after one hour.

Hashes: codes and challenges have 256 random bits, so one SHA-256 is
enough, as for M8 tokens. The recovery code has 100 bits, so SHA-256 is
enough there too, and the M9 limit stops guessing.

### The web app and the admin site

- The web app (M10) gets the sign-in page with two buttons, `/invite`,
  `/recover`, and the passkey list on the account page. It calls WebAuthn
  through `dart:js_interop`, as the extension calls the Chrome APIs today.
  No new dependency.
- The Content-Security-Policy of M10 stays. WebAuthn needs no change to
  it.
- The admin site (#13) gets "Invites": make, list, and cancel. It keeps
  its GitHub sign-in and `ATODE_ADMIN_GITHUB_IDS`.

### Configuration

| Name | Meaning |
|---|---|
| `ATODE_PASSKEY_RP_ID` | The RP ID. Default: the host of the public origin |
| `ATODE_PASSKEY_ORIGINS` | Extra allowed origins: Android key hashes, and an extension origin if GH53-AC1 needs it |
| `ATODE_EXTENSION_IDS` | Extension IDs for the redirect, as in the first #27 draft |
| `ATODE_IOS_APP_IDS`, `ATODE_ANDROID_APPS` | The content of the two well-known files |
| `ATODE_ALLOWED_GITHUB_IDS` | As in M8: who may make an account with GitHub |

None is a secret. Passkeys need no key on the server.

### Dependencies

For the required parts, the server would add two packages:

| Package | Version | Published | Publisher | License | Use |
|---|---|---|---|---|---|
| [`cbor`](https://pub.dev/packages/cbor) | 6.5.4 | 2026-11-27 | darticulate.com | MIT | Read the attestation object and the COSE key |
| [`pointycastle`](https://pub.dev/packages/pointycastle) | 4.0.0 | 2025-02-19 | bouncycastle.org | MIT | Check ECDSA P-256 and RSA PKCS#1 v1.5 signatures. Pure Dart |

Both are older than 7 days on 2026-12-10. `pointycastle` had its last
release 22 months ago; its repository had a push on 2026-11-21. `crypto`
3.0.8 is there already, for SHA-256. The implementer checks the dates of
their transitive packages at pin time. The web app and the extension add
nothing.

The optional parts: Part G adds nothing more (RS256 with `pointycastle`,
and our own small reader for the key set and the token). Part H adds
nothing more (`pointycastle` has Argon2id). The mobile app (#22) would add
[`passkeys`](https://pub.dev/packages/passkeys) 2.24.2; #22 decides.

Looked at and not chosen: `passkeys_server` and `fido2` (see Q1);
`webcrypto` 0.6.2 (it loads BoringSSL as a native library);
`cryptography` 2.9.0 (its README says of ECDSA and RSA: "We don't have
implementations of these in pure Dart"); `jose` (three releases in the
last 5 days).

### Host move (#31)

The issuer, the RP ID, the allowed web origin, and the well-known files
all come from the one public origin. Passkeys ship after #31, on
`atode.nakamadevs.com`. On the old host, `/oauth/*` and the metadata
answer 308 to the same path on the new host. The passkey routes and the
well-known files do not redirect: a passkey works only on the page of its
own host.

### What #51 can build on

The metadata, the authorize and token routes, PKCE, and the registry are
standard. The remote MCP server would add protected resource metadata, an
audience, and a way for unknown clients to register. This spec decides
none of that.

## Dependencies and order

1. #31: the final host. Passkeys depend on it.
2. #54: the token model. This spec issues its device sessions.
3. The spike (Part A).
4. Server Part B, then Part C; the web app and admin pages with Part B;
   the extension (Part D) after Part C; then E2E and the releases.
5. #13 must be on `main` for the invite screen. Until then, a server
   command makes the first invite.

It unblocks #22, #28, #30, #34 (GH34-AC3, AC4, AC18, AC19, which still
name AuthKit and need a new text), and the sign-in of the local MCP
server.

## Risks

- **Our own WebAuthn code.** A missed check is a security defect. The
  defense: one test for each refusal, fixed byte vectors, the second check
  of GH53-AC2, real devices in GH53-AC4, and a small reader that refuses
  what it does not know.
- **`pointycastle` is slow to release.** If a defect is found, the fix can
  be late. The code uses only two of its signers, behind one interface, so
  a change of package is small.
- **A lost device.** A person with one passkey that is not synced, no
  GitHub link, and no recovery code is locked out until the owner makes a
  recovery invite. The sign-up page says so and shows the code.
- **The RP ID is permanent.** A second host change would end all
  passkeys. Related Origin Requests could bridge it in Chrome and Safari,
  but "Firefox is still considering the feature"
  ([web.dev](https://web.dev/articles/webauthn-related-origin-requests)).
- **The extension window.** WebAuthn in `launchWebAuthFlow` is not
  documented. GH53-AC1 checks it first, with a documented fallback.
- **iOS origin.** Apple does not document it. GH53-AC3 measures it.
- **Apple's file cache.** A change to the iOS app list can take a day to
  reach devices, and there is no way to hurry it.
- **App Store rules for the iOS app.** An app with accounts "must also
  offer account deletion within the app" (guideline 5.1.1(v)). Atode has
  no account deletion yet. That is work for #22, with or without Sign in
  with Apple. We did not check the guideline on third-party sign-in
  (4.8) for an app that shows a GitHub button; #22 must.
- **Any local program can start a loopback hand-off.** The page names the
  client kind and the port, and the person must allow it. This is the RFC
  8252 model.
- **Two screens with GitHub.** GitHub, then Allow. With a passkey it is
  one.

## Owner answers

The owner answered on 2026-12-10, on #53: "#53 all recommended".

1. Fallback and recovery: (a). No password. Part H is out.
2. Native Apple and Google sign-in on mobile: (a). Not now. Part G stays
   in this spec for a later yes.
3. Account creation with a passkey: (a). An invite link from the admin
   site, for one use and 7 days.

Also from the owner on that date: passkeys ship only on the final host,
and the two phone steps of the spike (GH53-AC3) move to
[#22](https://github.com/NakamaDevs/atode/issues/22).

The host is final. #31 is closed, and the server answers at
`https://atode.nakamadevs.com`. So the relying party ID is
`atode.nakamadevs.com`.

The questions as they were:

1. **Fallback and recovery (Q2).**
   (a) No password. Recovery is a second passkey, the GitHub link, one
   saved recovery code, and a recovery invite from you. No email.
   (b) As (a), plus a username and password (Part H).
   (c) Recovery by email: needs an SMTP sender and a stored email address.
   Recommendation: (a). A password is the one method here that a false
   page can steal, and it brings a blocklist, a throttle, and a change
   form.
2. **Native Apple and Google sign-in on mobile (Q4).**
   (a) Not now. The phones use passkeys, which iCloud Keychain and Google
   Password Manager keep and sync, plus GitHub.
   (b) Add both now (Part G), with the Apple and Google owner steps.
   Recommendation: (a). Part G stays in the spec for a later yes.
3. **Who can make an account with a passkey?**
   (a) A person with an invite link that you make in the admin site, good
   for one use and 7 days. This is your Q2 answer of 2026-12-09, used for
   passkeys.
   (b) Anyone (open sign-up).
   (c) Nobody new for now: only accounts that exist add passkeys.
   Recommendation: (a).

Two choices that this spec makes from the evidence, for you to overrule:
our own WebAuthn code and not the Serverpod auth module (Q1, Q3), and the
device flow as an optional later part (Part F).

## Evidence

The build of 2026-12-10. Release notes and files are in `evidence/<tag>/`
of each release.

### What proves each part

| Criteria | Proof |
|---|---|
| GH53-AC1, AC2 (spike) | `docs/research/2026-12-10-passkey-spike.md`. The sign-in window of `chrome.identity` can use a passkey, so the extension uses it. The fallback is not built |
| GH53-AC5 to AC10 (the WebAuthn check, the origin list) | `packages/atode_server/test/webauthn_test.dart`, `test/passkey_config_test.dart` |
| GH53-AC9, AC11 to AC30 (challenges, invites, sign-in, passkey list, recovery, well-known files, hand-off, limits, no secret stored) | `test/integration/passkey_sign_in_test.dart`, `test/integration/sign_in_limits_test.dart`, and the admin, account, and web file tests of the server |
| The web app and the admin app | `apps/web/test/passkey_api_test.dart`, `passkey_controller_test.dart`, `apps/admin/test/invites_test.dart` |
| The client half of the hand-off | `packages/atode_client/test/browser_handoff_test.dart` |
| GH53-AC31, AC32 (extension) | `apps/chrome_extension/test/sign_in_commands_test.dart`, `options_controller_test.dart`, `manifest_test.dart` |
| GH34-AC3, AC4 (CLI) | `packages/atode_cli/test/sign_in/browser_sign_in_test.dart`, `test/cli/commands_test.dart` |
| GH53-AC33, AC34, GH34-AC18 | `e2e/scenarios/gh53_sign_in_test.dart`: Chrome headless with the virtual authenticator, a local server, a stub GitHub, and synthetic accounts |
| GH53-AC35 | The M5 E2E. Its one change is the permission list, which now has `identity` |
| GH53-AC36, the automatic part | `mise run smoke`: the metadata, an unknown client, and a made-up passkey answer |

### What changed in the build

- **The extension ID.** The manifest has a `key`. The ID is
  `hcmmleoimidfhekojfiemiehkocohfod` on every computer. The private key was
  made for this purpose and deleted: an unpacked extension and the zip need
  only the public key. The Chrome Web Store gives an item its own ID and
  can refuse a manifest with a `key`. This was not tested. Before a store
  release, check it, and add the store ID to `ATODE_EXTENSION_IDS`.
- **The secret scan** allows the exact public key of the manifest
  (`.gitleaks.toml`). Another value in that field still fails.
- **A passkey is the consent** in a hand-off (GH53-AC22): the sign-in page
  names the client, and no second page follows. The GitHub path has the
  consent page.
- **The flow cookie** has path `/` (see
  [Codes, cookies, and what is in a URL](#codes-cookies-and-what-is-in-a-url)).
- **An ended request** answers 400 with `no_request` (GH53-AC24).
- **The token and revoke routes** answer with
  `Access-Control-Allow-Origin: *`. The extension has no host permission
  and must read the answer. The routes use no cookie.
- **A made-up passkey answer** gets 403, and the smoke check accepts it.
- **The passkey routes give no device session to an app.** The route table
  says that `POST /auth/passkey/sign-in` gives an app a device session.
  The build gives the web session cookie or a hand-off redirect only. The
  app path comes with #22. The table also has no row for
  `GET /oauth/consent`, the consent page of the GitHub path.
- **The CLI** got `atode login --no-browser`. It prints the address and
  opens nothing. The E2E uses it, so no test opens a browser of the person.
- **`atode logout`** revokes a device session on the server. The first text
  of GH34-AC8 said that it could not.
- **Recovery by email** is not here. It is
  [#55](https://github.com/NakamaDevs/atode/issues/55). Its hook is the
  recovery invite for one account (`Passkeys.createInvite(accountId: ...)`),
  which the admin site already uses.
- **Tests first.** Most tests were written together with the code, not
  before it. The spike and the WebAuthn check had their tests first.

### What the local review changed

Six local reviews read the branch before the push. They found no defect of
priority 0 or 1. These fixes came from them, each with a test:

- A challenge that a web session got works only while that session lives.
  The registration reads the session cookie again (GH53-AC15).
- The pending-request limit: see GH53-AC29. The replay rule: see
  GH53-AC26. The cancel answer: see GH53-AC12.
- The start check of the passkey settings uses the real public origin when
  the configuration has it. Before, a correct `ATODE_PASSKEY_ORIGINS` with
  the public origin stopped the start, and a wrong relying party ID
  passed the start and failed each request (GH53-AC10).
- The cleanup deletes a challenge after one hour, not one day.
- `atode login` keeps waiting after a callback with a wrong `state`: a
  page or a program on the computer can send one. It starts the wait
  before it opens the browser, and gives the opener 15 seconds.
- The extension clears its settings before it calls `/oauth/revoke`, and
  waits 10 seconds for that call at most.
- The web app shows a new recovery code in every phase of the page.
- New tests for rules that had none: two registrations with one invite
  or one recovery code, a replayed sign-in answer, the 5-minute limit,
  the purpose of a challenge, a user handle of another account, a
  credential ID in use, the stored counter, and one code for one request.

Known and not changed:

- A client that still has the old server address
  (`https://atode-hdd.exe.xyz/`) cannot sign in through the browser. The
  old host redirects to the new one, and the answer then names the new
  host as the issuer. The client refuses it. Set the new address first.
  The token sign-in on the old address still works (#31).
- When the person cancels at GitHub inside a hand-off window, the window
  shows the web app with "sign-in failed". The client gets no redirect
  and stops at its own time limit.
- The 5 client IDs are in two lists: the server registry and
  `HandoffClients` in `atode_client`. No test compares them.

### Not built

- Part F (the device flow), Part G (native Apple and Google sign-in), and
  Part H (a password). The owner said no to G and H for now. F stays
  optional.
- A passkey inside a phone app, and the two phone steps of the spike
  (GH53-AC3): [#22](https://github.com/NakamaDevs/atode/issues/22).
- The Alfred workflow, the desktop app, and the local MCP server have a
  `client_id` in the registry. Alfred and the MCP server sign in through
  `atode login`. The desktop app has no sign-in code from this issue.
- Sign-in in the local stack of `mise run dev` (#48): it has no admin site
  to make an invite.

### Not checked by an automatic test

These need the owner, a real authenticator, and production (GH53-AC4,
GH53-AC36, GH34-AC19). No agent does them: they use the owner's account.

1. Make an invite on the admin site, open it, and make a passkey with
   Touch ID or iCloud Keychain. The admin site needs the "Atode Admin"
   OAuth App of #13.
2. Sign out, and sign in with the passkey.
3. Load the extension of this release, select "Sign in", and allow with
   the passkey. Save a page and see it in the web app.
4. Run `atode login` and allow with the passkey. Run `atode save` and
   `atode search`.
5. Sign in on a second computer with the phone and the QR code.
6. Use the recovery code one time.

Also not checked: Chrome on Linux and on Windows, a security key, Google
Password Manager, and a browser other than Chrome.
