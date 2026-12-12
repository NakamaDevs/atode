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

**GH53-AC1. A passkey in the extension hand-off.** Given a page of our host
that calls `navigator.credentials.get`, when the test extension opens it
with `launchWebAuthFlow`, then the record says whether Chrome shows the
passkey prompt in that window, on macOS. If it does not, the record tests
the fallback: the options page of the extension calls WebAuthn with our RP
ID (Chrome 122 or later, host permission for our host), and the server
allows the origin `chrome-extension://<id>`. The result decides
GH53-AC31. Proof: manual, recorded, with screenshots.

**GH53-AC2. The software authenticator.** Given our test authenticator,
when its output goes through a second, independent WebAuthn check (a
maintained relying-party library in another language, run only in the
spike), then that check accepts it. So our tests do not prove our code
against our own error. Proof: spike record.

**GH53-AC3. Phone origins.** Given a development build with the `passkeys`
package, the associated domain in developer mode, and a test
`assetlinks.json`, when a passkey is made on an iPhone and on an Android
phone, then the record has the exact `origin` of each `clientDataJSON` and
the COSE algorithm of each key. Proof: manual on real devices. This needs
the owner's phones and the Apple team, so the owner can move it to #22.

**GH53-AC4. Real authenticators.** Given the spike server code for
sections 7.1 and 7.2, when Chrome on macOS with iCloud Keychain, Chrome
with Google Password Manager, and one more provider if the owner has one
(a security key, or Windows Hello) register and sign in, then each passes,
and the record lists the algorithm, the flags, and the counter of each.
Proof: manual, recorded.

### Part B. Passkeys, invites, and recovery (server and web app)

**GH53-AC5. Options for a new passkey.** Given a valid invite, or a web
session, when the client asks for registration options, then the answer
has a new random challenge of 32 bytes, `rp.id` equal to the configured RP
ID, the user handle of the account (a new one for an invite, kept with the
challenge until the account exists), `pubKeyCredParams` with -7 and -257,
`attestation: "none"`, `residentKey: "required"`, `userVerification:
"required"`, and the account's passkeys in `excludeCredentials`. With no
invite and no session, the call fails and stores nothing. Proof:
integration.

**GH53-AC6. Registration checks.** Given a registration answer, then the
server refuses it, and stores no passkey, in each of these cases: `type`
is not `webauthn.create`; the challenge is unknown, used, or older than 5
minutes; the origin is not on the list; `crossOrigin` is true; the
`rpIdHash` is wrong; the UP flag or the UV flag is not set; BS is set
without BE; the `alg` is not -7 or -257, or does not match the key; the
attestation format is not `none`; the credential ID is longer than 1023
bytes or is in use; bytes follow the CBOR item. A correct answer stores
the passkey. Proof: unit for each case, and one integration test.

**GH53-AC7. Sign-in checks.** Given a sign-in answer, then the server
refuses it in each of these cases: `type` is not `webauthn.get`; a wrong,
used, or old challenge; an origin that is not on the list; a wrong
`rpIdHash`; UP or UV not set; BS without BE; BE different from the stored
value; a credential that is unknown or that belongs to another user
handle; a signature that does not match the stored key. A refusal counts
as one failure in the M9 failure limit. Proof: unit for each case, and one
integration test.

**GH53-AC8. The counter.** Given a passkey with a stored counter above 0,
when a sign-in has a counter that is not higher, then the server refuses
it and writes one log line with the passkey row ID. When both are 0, the
sign-in passes. Proof: unit.

**GH53-AC9. Challenges.** Given a challenge, then the database has only
its SHA-256, it works one time, and it ends after 5 minutes. A challenge
for sign-in does not work for registration, and the reverse. Proof:
integration with a fake clock.

**GH53-AC10. The origin list.** Given `ATODE_PASSKEY_ORIGINS`, when the
server starts, then each entry must be the public origin, an
`android:apk-key-hash:` value with 43 base64url characters, or a
`chrome-extension://` origin with a 32-letter ID. A bad entry stops the
server and names the variable. The public origin is always on the list.
Proof: unit.

**GH53-AC11. Sign-up needs an invite.** Given a person with no account,
when that person opens `/invite#<code>` and registers a passkey with a
display name, then the server makes the account and the passkey in one
transaction, marks the invite used, and signs the person in. A code that
is unknown, used, or past its time gets "This invite does not work", and
the server stores nothing. Two requests with one code make one account.
Proof: integration.

**GH53-AC12. Invites come from the admin site.** Given the admin site
(#13) and an admin, when the admin makes an invite with a note, then the
page shows the link one time. The database has only the SHA-256 of the
code. The list shows the note, the created time, the end time (7 days),
and the state, and never the code. The admin can cancel an unused invite.
A cancel of a used or canceled invite gets `409`, changes nothing, and
writes no log line. Proof: integration on the admin port.

**GH53-AC13. An invite for an existing account.** Given the admin site and
an account, when the admin makes a recovery invite for that account, then
the link lets one new passkey be added to that account, and to no other.
Proof: integration.

**GH53-AC14. Sign in on the web app.** Given the sign-in page of the web
app, then "Sign in with a passkey" is the first action and "Sign in with
GitHub" the second. When the person signs in with a passkey, then the
server sets the M8 session cookie, with the life that #54 gives it. The
page never holds a token. Proof: integration, and E2E with a virtual
authenticator of Chrome.

**GH53-AC15. Manage passkeys.** Given a web session, then the account page
lists each passkey with its label, created date, last used date, and
"synced" or "this device only". The person can add one, rename one, and
delete one. The last passkey cannot be deleted when the account has no
GitHub link. No answer holds a public key or a credential ID. Proof:
integration, and a unit test of the view.

**GH53-AC16. Link GitHub.** Given a web session from a passkey, when the
person selects "Add GitHub sign-in" and completes the GitHub flow, then the
account gets that GitHub user ID. If another account has that ID, nothing
changes and the page says so. The link does not need the GitHub allowlist:
the account exists already. Proof: integration with the stub GitHub.

**GH53-AC17. The recovery code.** Given a new account, then the server
shows one recovery code one time: 20 characters from a 32-character
alphabet (100 bits), in groups of 5. The database has only a hash. Given
the code on the recovery page, then the person can register one new
passkey, the code stops working, and the page shows a new code. A wrong
code counts in the M9 failure limit. The web app can make a new code,
which ends the old one. Proof: integration.

**GH53-AC18. The well-known files.** Given `ATODE_IOS_APP_IDS` and
`ATODE_ANDROID_APPS`, then the server answers
`/.well-known/apple-app-site-association` and
`/.well-known/assetlinks.json` with status 200, `Content-Type:
application/json`, no redirect, and the documented content. With an empty
variable, the route answers 404. On the old host (#31), the two routes do
not redirect. Proof: integration.

### Part C. The browser hand-off (server)

**GH53-AC19. The client registry.** Given the registry, when a redirect
URI is checked, then these pass: `https://<allowed id>.chromiumapp.org/oauth`
for the extension kind, and `http://127.0.0.1:49152/callback` and
`http://[::1]:8080/callback` for the loopback kinds. These fail: another
extension ID, another path, a trailing slash, `localhost`, no port, port 0
or 65536, a port with a leading zero, a query, a fragment, user info, and
a loopback URI for the extension kind. A bad `ATODE_EXTENSION_IDS` entry
stops the server. Proof: unit.

**GH53-AC20. Authorize errors.** Given an unknown `client_id` or a
redirect URI that the registry does not allow, when `/oauth/authorize`
runs, then it answers 400 with an HTML page and never redirects. Given an
allowed redirect and a missing `state`, a missing `code_challenge`, a
method that is not `S256`, or a `response_type` that is not `code`, then
it redirects with the RFC 6749 error and the `state`, and stores nothing.
Proof: integration.

**GH53-AC21. The sign-in page.** Given a valid authorize request, then the
server stores a pending request, sets the flow cookie, and shows a page
with: the client kind, the label, the redirect host (`127.0.0.1 port N` or
the extension ID), "Allow with a passkey" first, "Sign in with GitHub"
second, and "Deny". The page shows these also when the browser has a web
session: each client sign-in checks the person again. Proof: integration.

**GH53-AC22. Allow with a passkey.** Given the sign-in page, when the
person completes the passkey prompt, then the server checks it as in
GH53-AC7, binds the account to the pending request, and redirects to
`redirect_uri?code=…&state=…&iss=<public origin>`. The passkey prompt is
the consent: one step. It makes no web session. Proof: integration.

**GH53-AC23. Allow with GitHub.** Given the sign-in page, when the person
selects GitHub, then the M8 flow runs, and the callback returns to a
consent page with Allow and Deny. Allow needs the flow cookie, the form
value, and an `Origin` equal to the public origin. A GitHub user with no
account who is not on `ATODE_ALLOWED_GITHUB_IDS` gets
`error=access_denied`, and the server stores nothing. Proof: integration
with the stub GitHub.

**GH53-AC24. Deny and time.** Given Deny, then the server redirects with
`error=access_denied`. Given a pending request older than 10 minutes, then
every step answers 400. Either way the request ends. Proof: integration
with a fake clock.

**GH53-AC25. The exchange.** Given a code with the right `code_verifier`,
`redirect_uri`, and `client_id`, when the client posts to `/oauth/token`,
then it gets a device session (#54) for a client with the label and kind
of the request, plus the account's display name. The response has
`Cache-Control: no-store`. A wrong verifier, redirect, or client, or a
post after 60 seconds, fails with `invalid_grant`, and the code no longer
works. Proof: integration with a fake clock.

**GH53-AC26. A code works one time.** Given a code that was exchanged,
when it is posted again, then the post fails with `invalid_grant`, and the
server revokes the device that the first exchange made. When that device
signed in again after it (the same installation ID), the replay of the
older code revokes nothing. Proof: integration.

**GH53-AC27. One device, one row.** Given a client with installation ID X,
when the same installation signs in again, then the server reuses the
client row and ends its older tokens. Another installation ID, or none,
makes a new client. The device list shows each with kind, label, created,
last used, and the sign-in method. Proof: integration.

**GH53-AC28. Revoke.** Given a device session, when the client posts it to
`/oauth/revoke`, then the client and all its tokens end, and the answer is
200. An unknown token also gets 200. Given "Revoke" in the web app, then
the next call of that device fails at once. Proof: integration.

**GH53-AC29. Limits.** Given failed exchanges, failed passkey sign-ins, or
wrong recovery or invite codes from one address, when they pass the M9
failure limit, then the next request gets 429 with `Retry-After`. Given 5
live pending requests from one address, then a sixth authorize gets 429.
A new authorize of a browser ends the earlier request of that browser. An
authorize that is not a page load (`Sec-Fetch-Dest` is not `document`)
gets 400 and makes no request, so another site cannot use up the limit.
Proof: integration with a fake clock.

**GH53-AC30. Nothing secret is stored or logged.** Given a full sign-up,
hand-off, and recovery, then no table holds a token, a code, a verifier, a
challenge, an invite code, a recovery code, or a cookie key in clear. The
captured server log holds none of them, and no `state`. No device token is
in a URL: a test reads every `Location` header and every request line of
the run. Proof: integration that searches the rows, the log, and the
URLs.

### Part D. The Chrome extension

Whether you sign in through the browser or paste a token, the extension
keeps [one library per Chrome profile](m5-extension-sync.md#one-library-per-chrome-profile).
Signing out keeps the local links.

**GH53-AC31. Sign in.** Given Options with no settings, then "Sign in" is
the first action and "Use a token instead" the second. "Sign in" makes a
verifier and a `state`, and starts the hand-off in the way that GH53-AC1
chose. Given a returned URL with a wrong `state`, a wrong `iss`, or an
`error`, then the extension saves nothing and shows "Sign-in failed", or
"Not invited" for `access_denied`. Proof: unit with a fake
`chrome.identity`.

**GH53-AC32. Signed in.** Given a completed exchange, then the extension
stores the device session as #54 says, and Options shows "Signed in as
<name> (Chrome on macOS)" and "Sign out". Sign out calls `/oauth/revoke`
and clears the settings. The token never shows in a page. Proof: unit.

### Part E. End to end and deployed

**GH53-AC33. Passkey E2E.** Given the local stack, an invite from the
admin routes, and Chrome with a virtual authenticator (the WebAuthn
commands of the DevTools protocol), when a new person opens the invite,
registers a passkey, and later signs in, then the web app shows the
person's links page, and the device list is empty. Proof: E2E
(puppeteer-dart), synthetic data.

**GH53-AC34. Extension E2E.** Given a fresh extension with a fixed `key`,
the local stack, and the virtual authenticator, when the person selects
"Sign in" and allows with a passkey, then the extension saves a page, the
page syncs, and the web app lists "Chrome on <OS>". Sign out revokes the
device. The same run with the stub GitHub in place of the passkey also
passes. The token is in no page DOM and no URL of the run. Proof: E2E. If
the virtual authenticator does not work in the hand-off window, the
record says so, and this criterion uses the GitHub path plus the manual
check of GH53-AC1.

**GH53-AC35. Token fallback E2E.** Given a fresh extension, when the
person pastes a token from the web app, then it syncs as today. Proof: the
M5 E2E, unchanged.

**GH53-AC36. Deployed.** Given the deployed server, when `mise run smoke`
runs, then `/.well-known/oauth-authorization-server` answers with the
deployed origin as issuer, an authorize request with an unknown
`client_id` answers 400, and a passkey sign-in with a false answer is
refused. Given production, when the owner makes an invite, registers a
passkey on the Mac, signs in from the packed extension, and signs in again
from a second device with the phone (QR code), then both devices show in
the list. Proof: smoke output, and a manual record with no token, code, or
cookie.

### Part F. Optional: the device flow for terminals

Only if the owner asks for it. It is for a terminal with no browser, such
as an SSH session. The loopback hand-off covers every other case.

**GH53-AC37.** Given `POST /oauth/device_authorization` with a loopback
client kind, then the answer has a `device_code` (32 random bytes), a
`user_code` (8 characters from a 20-letter alphabet), `verification_uri`
(`<public origin>/device`), `expires_in` 600, and `interval` 5. The
database has only hashes. Proof: integration.

**GH53-AC38.** Given the page `/device`, when the person enters the code,
then the page shows the client kind and "Only continue if you started this
sign-in on your own computer", and then the sign-in page of GH53-AC21. At
most 5 wrong codes for each address in 10 minutes. The page never takes
the code from the URL. Proof: integration.

**GH53-AC39.** Given a poll of `/oauth/token` with the device grant, then
it answers `authorization_pending`, `slow_down` for a poll that is too
soon, `access_denied`, `expired_token`, or one device session, one time.
Proof: integration with a fake clock.

### Part G. Optional: native Apple and Google sign-in on mobile

Only if the owner answers yes to open question 2. The app gets an ID token
from the system kit and posts it one time to `POST /auth/native/sign-in`.

**GH53-AC40. The nonce.** Given `POST /auth/native/nonce`, then the server
returns 32 random bytes as base64url and stores the SHA-256, for 5
minutes. Given an ID token, then its `nonce` claim must equal a stored,
unused nonce, which then ends. A token with no nonce, an unknown nonce, or
a used nonce is refused. Proof: integration.

**GH53-AC41. Signature and keys.** Given an ID token, then the server
accepts only `alg` RS256, reads the key by `kid` from the cached key set
of the issuer, and checks the signature. It never reads a key or a URL
from the token header. `none`, `HS256`, and an unknown `kid` are refused.
Proof: unit with test keys.

**GH53-AC42. The key cache.** Given the key URLs
`https://appleid.apple.com/auth/keys` and
`https://www.googleapis.com/oauth2/v3/certs`, then the server caches each
set for the `max-age` of the answer, at least 5 minutes and at most 24
hours. An unknown `kid` makes one new fetch, at most one for each minute
and issuer. When the fetch fails, cached keys still work. A fetch has a
10-second limit and a 64 KiB limit, and follows no redirect. Proof:
integration with a stub key server and a fake clock.

**GH53-AC43. Claims.** Given a signed token, then the server refuses it
unless: `iss` is `https://appleid.apple.com`, or for Google
`accounts.google.com` or `https://accounts.google.com`; `aud` is on
`ATODE_APPLE_AUDIENCES` (the bundle ID) or `ATODE_GOOGLE_AUDIENCES` (the
Web client ID); and `exp` is in the future, with 60 seconds of leeway.
Proof: unit for each claim.

**GH53-AC44. Identity and the Apple relay.** Given a valid token, then the
server finds the account by (`provider`, `sub`) only. It never matches on
an email address. With no such identity, the request needs a valid invite,
which then binds the identity to a new account, or a web-made link code,
which binds it to an existing one. With neither, the answer is "not
invited" and nothing is stored. The server keeps the email only to show
it, and marks an Apple relay address (`is_private_email`, as a string or a
Boolean). Proof: integration.

**GH53-AC45. Result.** Given a bound identity, then the answer is one
device session (#54), and the device list shows "Apple" or "Google" as the
method. Proof: integration.

### Part H. Optional: a password

Only if the owner chooses option (b) of open question 1.

**GH53-AC46.** Given a web session, when the person sets a username and a
password, then the server refuses a password under 15 characters, over
128, or on the blocklist file, and gives the reason. It stores an Argon2id
hash (m=19456, t=2, p=1, 16 random bytes of salt) in PHC format. Proof:
unit and integration.

**GH53-AC47.** Given a username and password on the sign-in page, then a
correct pair signs in, and a wrong pair gets one generic error. After 10
failures in a row for one account, password sign-in for that account stops
for 15 minutes; passkeys still work. Each failure also counts in the M9
limit. At most 2 hashes run at one time; more requests get 429. Proof:
integration with a fake clock.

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
