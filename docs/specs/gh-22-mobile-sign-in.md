# GH-22 spec: sign in to the mobile app with a passkey

Issue: [#22](https://github.com/NakamaDevs/atode/issues/22).
Milestone: Mobile app v1. Components: server and mobile.
Builds on: [GH-53](gh-53-client-sign-in.md) (passkeys and the browser
hand-off), [GH-54](gh-54-refresh-tokens.md) (the device session), and
[v2-mobile-app.md](v2-mobile-app.md) (the app, #18 to #21).

History:

- 2026-12-08: the issue asked for GitHub sign-in with a custom-scheme
  redirect.
- 2026-12-14: rewritten for the sign-in that #53 built. The owner asked to
  continue the mobile app on 2026-12-14.
- 2026-12-14: the owner gave the Apple team ID `SZP43QR59Q` (Individual).
  A team ID is public: it is in the Apple file. The owner also chose the
  app ID `com.nakamadevs.atode`. The Android key was still open.
- 2026-12-28: the Android part. Mobile 0.9.0 is on the Play internal track
  (#67), so the app has a stable certificate. The owner asked for the
  passkey sign-in in the Android app too. See
  [The Android app](#the-android-app-added-2026-12-28).

## Goal

A person signs in to the phone app one time, with the passkey sheet of the
system: a face, a fingerprint, or the phone code. The app gets its own
device session and keeps it in the Keychain or the Keystore. No password,
no token to copy, and no code that another app can catch.

"Sign in with GitHub" stays as a second way. It opens the browser hand-off
of #53. "Use a token instead" from #20 stays as the last way.

## Owner decisions that this spec follows

| Date | Decision | Where |
|---|---|---|
| 2026-12-08 | A browser-style sign-in is the main way to connect a client. A pasted token is the fallback (#20) | #22 comment |
| 2026-12-10 | Passkeys are the default sign-in. GitHub stays as a second option | #53, [GH-53](gh-53-client-sign-in.md#owner-decisions-that-this-spec-follows) |
| 2026-12-10 | Native Sign in with Apple and Google sign-in: not now. GH-53 Part G waits for a later yes | [GH-53 owner answers](gh-53-client-sign-in.md#owner-answers), question 2 |
| 2026-12-10 | "I really don't like cookie based auth", "specially for the mobile apps". The apps get a bearer device session | #53 |
| 2026-12-10 | Sign in one time for each device (#54) | #54 |
| 2026-12-10 | The phone step of the passkey spike (GH53-AC3) moves to #22 | #22 comment |
| 2026-12-14 | Continue the mobile app | relayed by the coordinator |
| 2026-12-28 | The passkey sign-in must also work in the Android app, not only on macOS and iOS | relayed by the coordinator |

The 2026-12-10 comment on #22 about Sign in with Apple and Google sign-in
was before the owner answered #53. The #53 answer ("not now") is the later
decision. This spec follows it.

## Scope and non-goals

In scope:

- The phone step of the spike: GH22-AC1 (was GH53-AC3).
- Server: the app path of the passkey routes, which gives a device
  session to an app (GH-53 named it, and did not build it).
- Server: two new hand-off clients, `atode-ios` and `atode-android`, with an
  `https` redirect on our host that only our app can receive.
- Server: the `applinks` part of the Apple file, for that redirect.
- App: "Sign in with a passkey", "Sign in with GitHub", "Use a token
  instead", sign-out, and the device session in secure storage.

Non-goals:

- Making an account in the app. A new person opens the invite link in the
  browser of the phone (GH53-AC11). The passkey that the phone makes there
  is in iCloud Keychain or Google Password Manager, so the app can use it.
- Adding a passkey, the recovery code, and the recovery email in the app.
  The web app does these (#53, #55).
- Native Sign in with Apple and Google sign-in (GH-53 Part G).
- The share extension. It never reads the token (v2 decision 6).
- TestFlight and the Play track (#21). App Store review rules (see
  [Risks](#risks)).

## Research

Read on 2026-12-14 from the repository. Platform facts come from GH-53
(read on 2026-12-10) unless a line says otherwise.

### What the server has today

- `POST /auth/passkey/options` and `POST /auth/passkey/sign-in` give a web
  session cookie, or continue a hand-off. They give no device session to
  an app. GH-53 records this gap in "Two choices that this spec makes from
  the evidence".
- `ATODE_PASSKEY_ORIGINS` takes `android:apk-key-hash:<43 base64url
  characters>`. It has no entry form for an iOS app, because the iOS origin
  is not known (GH53-AC3 did not run).
- `/.well-known/apple-app-site-association` has `webcredentials` only, from
  `ATODE_IOS_APP_IDS` (`<team id>.<bundle id>`). It has no `applinks`.
- `/.well-known/assetlinks.json` has `handle_all_urls` and
  `get_login_creds`, from `ATODE_ANDROID_APPS`
  (`<package>=<SHA-256 fingerprint>`).
- The hand-off registry
  (`packages/atode_server/lib/src/handoff/client_registry.dart`) has two
  redirect kinds: the extension and loopback. It has no app kind.

### The app today

- The iOS bundle ID and the Android application ID are
  `com.nakamadevs.atode`, final (owner, 2026-12-14). Release 0.1.0 used
  the provisional `dev.nakamadevs.atode` (GH-18 decision 5).
- The release APK is signed with the debug key of the runner, so each
  release has a different certificate (GH-18 decision 6). A passkey origin
  and an app link both depend on the certificate. So a stable signing key
  is a precondition of this issue on Android.
- iOS: a simulator build only. A device build, and an associated domain
  even on the simulator, need the Apple team of the owner (v2 Q5). The
  team ID is `SZP43QR59Q` (owner, 2026-12-14).
- #20 builds the token storage in `flutter_secure_storage` (V2-AC15).
  This issue stores the device session in the same store.

### The platform APIs

| Need | iOS | Android |
|---|---|---|
| Passkey sheet | `ASAuthorizationPlatformPublicKeyCredentialProvider`, relying party `atode.nakamadevs.com` | Credential Manager, `GetPublicKeyCredentialOption` |
| Bind the app to the host | Associated domain `webcredentials:atode.nakamadevs.com` and the Apple file | `assetlinks.json` with `get_login_creds` |
| Origin in `clientDataJSON` | Not documented. A forum report says `https://<rp id>`. GH22-AC1 measures it | `android:apk-key-hash:<base64url SHA-256 of the signing certificate>` |
| Browser for the hand-off | `ASWebAuthenticationSession` with an `https` callback (iOS 17.4 and later) | Auth Tab with an `https` redirect (Chrome 137 and later), else a Custom Tab and a verified App Link |
| Redirect that only our app gets | The `https` callback needs the associated domain. A universal link needs `applinks` in the Apple file | A verified App Link needs `handle_all_urls` and `autoVerify` |
| Secure storage | Keychain, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` | Keystore-backed cipher, excluded from Auto Backup |

The iOS 17.4 version is from memory of the Apple documents, not read again
on 2026-12-14. The Chrome 137 version is in the Auth Tab document (read on
2026-12-28). GH22-AC2 checks both on the simulator and the emulator.

Sources: [associated domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains),
[ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession),
[Credential Manager prerequisites](https://developer.android.com/identity/credential-manager/prerequisites),
[Auth Tab](https://developer.chrome.com/docs/android/custom-tabs/guide-auth-tab),
[App Links](https://developer.android.com/training/app-links/verify-android-applinks),
[RFC 8252 section 7.2](https://www.rfc-editor.org/rfc/rfc8252#section-7.2)
("claimed https scheme" redirects).

### Why not a custom scheme

Any app can register `atode://`. On Android the system can give the
redirect to the other app, and on iOS the result is not defined. With a
custom scheme alone, another app can catch the code. PKCE protects the
exchange, but the hand-off would still depend on one guard only. An
`https` redirect on our host goes to our app only, because Apple and Google
check the files on our host first. If the check fails, the redirect opens
our own page in the browser, and the code goes back to our server only.

### What iOS tells the app

On 2026-12-15 the owner's iPhone showed the sheet "You don't have any
passwords or passkeys saved for this app". When the owner closed it, the
app got `ASAuthorizationError.canceled` (1001). A person who closes a sheet
that has passkeys gets the same code. So the app cannot tell the two
cases apart.

- Developers on the Apple developer forums report that a cancel and "no
  credentials" both give `canceled`. A reply there says that a difference
  in timing is not a safe test, because the behavior can change
  ([thread 735867](https://developer.apple.com/forums/thread/735867),
  [thread 713321](https://developer.apple.com/forums/thread/713321)).
- `performRequests(options: .preferImmediatelyAvailableCredentials)`
  fails with no sheet when the phone has no passkey. But reports say that
  it does not include third-party providers such as 1Password
  ([thread 751705](https://developer.apple.com/forums/thread/751705),
  [thread 737010](https://developer.apple.com/forums/thread/737010)). The
  owner keeps passkeys in 1Password, so the app does not use this option.
- A vendor article says that code 1005 (`notInteractive`) means "no
  credential" with that option
  ([Corbado](https://www.corbado.com/blog/apple-passkey-error-codes)). This
  is not in Apple's documentation, and the app does not depend on it.

The production incident: the phone had no passkey for
`atode.nakamadevs.com`. An "Atode Passkey" item in 1Password was for another
site, so iOS did not offer it.

## Design

### Sign-in at a glance

```text
"Sign in with a passkey"  POST /auth/passkey/options {client_id}
                          -> passkey sheet of the system (RP atode.nakamadevs.com)
                          -> POST /auth/passkey/sign-in {client_id, label, installation_id}
                          -> device session (#54) in the body
"Sign in with GitHub"     browser hand-off (#53) with an https redirect on our host
                          -> one-time code with PKCE -> POST /oauth/token -> device session
"Use a token instead"     paste (#20), as today
```

### The passkey path (server)

- `POST /auth/passkey/options` takes an optional `client_id`. With
  `atode-ios` or `atode-android`, the challenge is bound to that client kind.
  A challenge for an app kind never gives a cookie or a hand-off redirect.
- `POST /auth/passkey/sign-in` takes `client_id`, `label`, and
  `installation_id` with the assertion. When the challenge is bound to an
  app kind, the answer is a device session in the body, with
  `Cache-Control: no-store`, and no cookie.
- The origin must be an app origin of that kind on the server list.
  Android: the key hash of a certificate in `ATODE_ANDROID_APPS`. iOS:
  the origin that GH22-AC1 records. A browser origin with a challenge
  that is not bound to an app never gets a token (GH-53 rule).
- An app-bound options call or sign-in with an `Origin` header gets 400.
  A browser sends `Origin` on each POST, and the native app sends none. So
  a page, also a page of our own host, gets no app challenge and no token
  (added 2026-12-14 in the local review).
- If GH22-AC1 shows that iOS sends `https://atode.nakamadevs.com`, the
  server cannot tell the iOS app from a page of our host by the origin.
  Then the iOS rule is: the web origin, plus a challenge bound to
  `atode-ios`, plus no web session cookie on the request. See
  [Risks](#risks).

### The hand-off path (server)

Two new rows in the client registry, with a new redirect kind `app`:

| `client_id` | Redirect URI | Name on the page |
|---|---|---|
| `atode-ios` | `https://atode.nakamadevs.com/app/oauth/ios` | iPhone app |
| `atode-android` | `https://atode.nakamadevs.com/app/oauth/android` | Android app |

The host is the host of the public origin, so a local stack uses its own
host. The match is exact: no other path, query, fragment, or port.

- `GET /app/oauth/ios` and `GET /app/oauth/android` answer a static page:
  "Go back to the Atode app". The page never shows the code, and it has
  `Referrer-Policy: no-referrer` and `Cache-Control: no-store`. The browser
  gets this page only when the app did not catch the redirect.
- The Apple file adds `applinks` with these two paths only, for the apps of
  `ATODE_IOS_APP_IDS`.

### The iOS hand-off (changed 2026-12-15)

The coordinator split the work: the iOS hand-off first, and Android after
the Play app (#67). Android follows in
[The Android app](#the-android-app-added-2026-12-28). The Apple file has no
Android path.

- The app opens the hand-off in `ASWebAuthenticationSession` with the
  callback `.https(host: <public host>, path: "/app/oauth/ios")`. iOS gives
  the matching redirect to the session, not to Safari, so the code never
  reaches a page. The callback needs iOS 17.4 or later
  ([Apple documentation](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession/callback)).
- Reports say that an `https` callback needs the associated domain with
  `webcredentials` for the host
  ([Aaron Parecki, 2024](https://aaronparecki.com/2024/04/11/23/2024-04-11%20OSW%20Native%20Apps%20Presented.pdf),
  [Auth0](https://support.auth0.com/center/s/article/auth0-https-scheme-does-not-work-for-ios-universal-link)).
  The app has `webcredentials:atode.nakamadevs.com` since 0.6.0. Apple
  does not say it in its documentation, so the Apple file also gets the
  `applinks` path of GH22-AC10.
- Below iOS 17.4 the app does not show "Sign in with GitHub". The passkey
  and the token stay. The app keeps iOS 15 as its lowest version.
- The session is not ephemeral (`prefersEphemeralWebBrowserSession` is
  false). It shares the cookies of Safari, so a person who signed in to
  the web app or to GitHub in Safari does not sign in again. iOS asks
  first: "Atode wants to use atode.nakamadevs.com to sign in".
- A developer reports that the `https` callback works on a phone but not
  on the simulator
  ([Apple forums 763621](https://developer.apple.com/forums/thread/763621)).
  GH22-AC2 records what the simulator does. If it fails there, GH22-AC16
  runs the iOS part on the owner's iPhone, by hand.

### The Android app (added 2026-12-28)

Read on 2026-12-28:
[sign in with a passkey](https://developer.android.com/identity/passkeys/sign-in-with-passkeys),
[Credential Manager prerequisites](https://developer.android.com/identity/credential-manager/prerequisites),
[Auth Tab](https://developer.chrome.com/docs/android/custom-tabs/guide-auth-tab),
[App Links](https://developer.android.com/training/app-links/verify-applinks),
[Play app signing](https://support.google.com/googleplay/android-developer/answer/9842756),
and [APK signature scheme v3.2](https://source.android.com/docs/security/features/apksigning/v3-2).

**Passkey.** The app calls Credential Manager with
`GetPublicKeyCredentialOption`, through the Pigeon API that iOS uses.
Android fetches `assetlinks.json` from the host of the relying party. The
app passes the origin of its own certificate, not a web origin.

- The passkey origins of Android come from `ATODE_ANDROID_APPS`: each
  certificate gives one `android:apk-key-hash:` origin. So the asset links
  and the origins cannot disagree. These origins work only for a challenge
  that is bound to `atode-android`. They do not widen the web list, as an
  entry of `ATODE_PASSKEY_ORIGINS` does.
- When the passkey signed an origin that is not on the list, the server logs
  that origin and nothing else of the request, as on iOS (GH22-AC1).
- Android does not always tell the app that no passkey is there. On an
  Android 15 emulator with no passkey, it shows the bar "Sign in another
  way" for a passkey on another device, and waits. When the person closes the
  bar, the app gets "canceled" (seen on 2026-12-28). So the cancel message of
  a passkey names both causes, as on iOS. Some devices answer "no
  credential", and then the app shows the "no passkey" message (GH22-AC21).
- A build with a debug key gets the same two answers. The app then says that
  the sign-in needs the app from Google Play.

**GitHub.** The app opens the hand-off in an Auth Tab with the `https`
redirect `/app/oauth/android`. The browser checks `assetlinks.json`, and
gives the redirect to the app as a result. The code never reaches a page or
an intent of another app.

- A browser without Auth Tab (Chrome before 137, and some others) opens a
  Custom Tab. Then the redirect comes back through an App Link. The app
  uses this way only on Android 12 or later, and only when Android verified
  the App Link of the host. An older Android can offer the redirect to
  another app.
- When neither way works, the app does not show "Sign in with GitHub".
- The App Link has the path `/app/oauth/android` only. So a link to the web
  app still opens in the browser.

**The certificates.** `ATODE_ANDROID_APPS` has the certificates that an
install from Play can have, and no other.

| Certificate (SHA-256) | Listed | Why |
|---|---|---|
| `E4:68:B0:D2:...:B2:45:46` | Yes | Play app signing, the classic key that Play Console shows as in use |
| `18:09:68:8F:...:DB:4E` | Yes | Play app signing: an earlier classic key or the post-quantum key |
| `2C:13:2A:BE:...:23:79` | Yes | Play app signing: the other one of the two |
| `46:36:AB:C9:...:B8:4A` | No | The upload key. It signs only the bundle for Play, and Play signs each install |
| A debug key | No | Anyone can make a build with a debug key |

Which Android version reports which of the three is **not confirmed**:

- Play Console shows `E4:68` in "App signing key, in use", with a
  post-quantum key in the same block. A separate table, "Earlier app signing
  keys", has one key with first use 2026-12-18. The record does not say
  which of `18:09` and `2C:13` is the earlier key.
- Play says that Android 17 and later use a hybrid of a classic and a
  post-quantum key, that Android 13 to 16 use the latest classic key, and
  that older versions can keep the earlier key. The scheme v3.2 document says
  that Android 17 takes the post-quantum key as the current identity.
- No document says which certificate goes into the passkey origin on
  Android 17. GH22-AC18 records the origin that the owner's tablet sends.

**The APK of the GitHub release** has a debug key that can change in each
release. So a passkey and the GitHub sign-in cannot work in it. It keeps
the token, and shows a clear message (GH22-AC21). A stable key for that APK
is a separate change.

**Self-hosted servers.** The App Link of the app names
`atode.nakamadevs.com` only. Android and the Auth Tab read `assetlinks.json`
from the host that the person signs in to. So a self-hosted server that
sets `ATODE_ANDROID_APPS` to the Play certificates could offer both ways.
Nobody tested this, so `docs/self-hosting.md` promises the token only.

**Old and unusual devices.** Without a passkey provider, or on a version of
Android that has none, the app says so, and the token stays (GH22-AC21).

### The app

- The sign-in screen has three buttons, in this order: "Sign in with a
  passkey", "Sign in with GitHub", and "Use a token instead".
- The passkey path uses Pigeon to the platform APIs (v2 decision 3), with no
  Flutter package. Android adds `androidx.credentials` 1.6.0 and
  `androidx.browser` 1.10.0, pinned. Both are stable releases of 2026-04-08
  and 2026-03-25.
- The hand-off path uses `HandoffRequest` from `package:atode_client`. The
  app writes no PKCE, `state`, or `iss` code of its own.
- The device session is a `DeviceCredential` (#54), refreshed by
  `DeviceAuth`, kept in the #20 store in `flutter_secure_storage`.
- The label is "iPhone app" on iOS and "Android app" on Android. The
  installation ID is random, made one time, and kept in the same store.
- "Sign out" calls `/oauth/revoke`, then deletes the session from the
  store, also when the server does not answer.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.
Server tests run the real server against Postgres, with the software
authenticator of GH-53 for the app origins. App tests use a fake of the
platform passkey API and a fake browser. Proof levels: unit, integration,
E2E (emulator or simulator against the local stack), deployed, and manual.

### Part A. Measure on real phones

The record is `docs/research/<date>-phone-passkey-spike.md`.

Changed on 2026-12-14 (coordinator): the iOS measurement uses the real
sign-in, not a separate spike build. The server ships with
`ATODE_IOS_PASSKEY_ORIGINS` empty, so it refuses every iOS sign-in. When the
passkey signed the assertion, the server logs the origin that it refused,
and nothing else of the request. A TestFlight build signs in on the
owner's iPhone, and the log line is the measurement. The setting then
gets that origin. On Android the origins come from the certificates, and the
same log line shows an origin that is not on the list.

```gherkin
Scenario: GH22-AC1 Record the passkey origin of each phone
  Given the development build has the associated domain or the asset link for atode.nakamadevs.com
  And the server serves the two well-known files for the development app IDs
  When the owner makes a passkey and signs in with it on an iPhone and on an Android phone
  Then the record has the exact clientDataJSON origin of each phone, for the registration and the sign-in
  And the record has the COSE algorithm of each key
  And the record has the OS version, the phone model, and the password manager that kept the passkey
  And the Android origin is the base64url SHA-256 of the signing certificate in the record
```

Proof: manual on real phones, with screenshots. It replaces GH53-AC3.

```gherkin
Scenario: GH22-AC2 Check the https redirect of the hand-off on both platforms
  Given a development build opens the hand-off with an https redirect on the test host
  When the hand-off redirects to that address
  Then the record says if ASWebAuthenticationSession on the simulator gives the redirect to the app
  And the record says if the Auth Tab or a verified App Link on the emulator gives it to the app
  And the record names the lowest iOS and Chrome versions that each path needs
```

Proof: manual on the simulator and the emulator, recorded. The iOS part
runs first. The Android part follows on 2026-12-28. The result sets
the minimum OS versions in the app.

### Part B. Server

```gherkin
Scenario: GH22-AC3 Bind a passkey challenge to an app client
  Given a request to POST /auth/passkey/options with client_id atode-ios or atode-android
  When the server makes the challenge
  Then the challenge is bound to that client kind
  And an unknown client_id gets 400 and no challenge
```

Proof: integration.

```gherkin
Scenario: GH22-AC4 Give an Android app a device session for a passkey
  Given a challenge bound to atode-android
  And an assertion with the android:apk-key-hash origin of a certificate in ATODE_ANDROID_APPS
  When the app posts it to /auth/passkey/sign-in with a label and an installation ID
  Then the answer is a device session in the body with Cache-Control: no-store
  And the answer sets no cookie
  And the device shows in the device list with the label
```

Proof: integration.

```gherkin
Scenario: GH22-AC5 Give an iOS app a device session for a passkey
  Given a challenge bound to atode-ios
  And an assertion with the iOS origin that GH22-AC1 recorded
  When the app posts it to /auth/passkey/sign-in with a label and an installation ID
  Then the answer is a device session in the body with Cache-Control: no-store
  And the answer sets no cookie
```

Proof: integration.

```gherkin
Scenario: GH22-AC6 Refuse a token to every other origin and challenge
  Given an assertion that is valid in all other checks
  When the origin is not an app origin of the bound client kind, or the challenge is not bound to an app
  Then the route gives no device session
  And a web origin with an unbound challenge still gets the web session cookie, as in GH-53
  And an app-bound challenge with a web session cookie on the request gets 400
```

Proof: integration.

```gherkin
Scenario: GH22-AC7 Reuse the device row of an installation
  Given an app installation signed in before with the same installation ID
  When it signs in again by either path
  Then the server reuses its row in the device list
  And the older tokens of that installation stop working
```

Proof: integration.

```gherkin
Scenario: GH22-AC8 Accept only the exact https redirect of each app client
  Given the registry has atode-ios and atode-android with the redirect kind app
  When it checks a redirect URI
  Then it accepts only https://<public host>/app/oauth/ios for atode-ios
  And it accepts only https://<public host>/app/oauth/android for atode-android
  And it refuses a custom scheme, another host, a port, a query, a fragment, user info, and a trailing slash
```

Proof: unit.

```gherkin
Scenario: GH22-AC9 Show a safe page when the app does not catch the redirect
  Given the browser opens /app/oauth/ios or /app/oauth/android with a code and a state
  When the server answers
  Then the page says to go back to the app and does not show the code or the state
  And the answer has Referrer-Policy: no-referrer and Cache-Control: no-store
```

Proof: integration.

```gherkin
Scenario: GH22-AC10 Add the app redirect paths to the Apple file
  Given ATODE_IOS_APP_IDS has one or more app IDs
  When a client requests /.well-known/apple-app-site-association
  Then the file keeps webcredentials for those apps
  And it has applinks for those apps with the path /app/oauth/ios only
  And the route still answers 200 with application/json and no redirect, as in GH53-AC18
```

Proof: integration, and the deployed check of GH22-AC17.

### Part C. App

```gherkin
Scenario: GH22-AC11 Show the three sign-in ways in order
  Given the app runs on iOS 17.4 or later
  When the sync screen opens
  Then it shows Sign in with a passkey, Sign in with GitHub, and Use a token instead, in this order
  And below iOS 17.4 it shows no Sign in with GitHub
  And on Android it shows the same three ways in the same order
  And on Android it shows no Sign in with GitHub when the browser has no Auth Tab and Android did not verify the App Link
```

Proof: widget test, and screenshots on the simulator and the emulator.

```gherkin
Scenario: GH22-AC12 Sign in with a passkey
  Given the platform passkey API returns an assertion for the challenge of the server
  When the person selects Sign in with a passkey
  Then the app posts the assertion with its client_id, label, and installation ID
  And it stores the device session in secure storage only
  And it shows the account name and starts a sync
```

Proof: unit with a fake passkey API and a fake server.

```gherkin
Scenario: GH22-AC13 Recover from a cancelled or failed passkey sheet
  Given the person cancels the passkey sheet, or the phone has no passkey for the host
  When the platform API returns
  Then the app stores nothing and stays on the sign-in screen
  And it offers Sign in with GitHub and the invite instructions when the phone has no passkey
```

Proof: unit.

```gherkin
Scenario: GH22-AC14 Sign in with GitHub through the hand-off
  Given the app starts a HandoffRequest with its client_id and https redirect
  When the platform browser returns the redirect with a code, the same state, and the server iss
  Then the app trades the code with its verifier and stores the device session in secure storage only
  And a wrong state, a wrong iss, an error, or a cancel stores nothing
```

Proof: unit with a fake browser, and E2E per GH22-AC16.

```gherkin
Scenario: GH22-AC15 Keep the device session secret and sign out
  Given the app has a device session
  When the person selects Sign out
  Then the app revokes the session on the server and deletes it from secure storage
  And it deletes the session also when the revoke call fails
  And no token, code, verifier, or assertion is in a log, a screenshot, an inbox file, or the file-backed store
  And on iOS the Keychain item is this-device-only, and on Android the store is excluded from Auto Backup
```

Proof: unit, and a search of the E2E logs and the app data folder.

### Part D. End to end and deployed

```gherkin
Scenario: GH22-AC16 Sign in end to end on the emulator and the simulator
  Given the local stack with a stub GitHub and a synthetic account
  When the app signs in with GitHub on the Android emulator and on the iOS simulator
  Then the app syncs a shared link with the device session
  And the web app shows the device in the device list
  And Revoke in the web app makes the next sync of the app ask for sign-in again
```

Proof: E2E with screenshots. The iOS run signs the build with the team
`SZP43QR59Q` for the associated domain. The Android run sets the App Link
state with `adb shell pm set-app-links`, because the emulator cannot verify
a local host.
The test build names `127.0.0.1` in its App Link: Android takes a domain with
a top-level domain or an IP address there, and not `localhost`. The two
release builds, `mobile:package` and `mobile:bundle`, read the manifest of the
finished file. They stop when it names a local host or does not name
`atode.nakamadevs.com`.

```gherkin
Scenario: GH22-AC17 Check the deployed server for the app routes
  Given the server is deployed with ATODE_IOS_APP_IDS and ATODE_ANDROID_APPS set
  When mise run smoke and mise run e2e:deployed run
  Then both well-known files answer 200 with application/json and no redirect
  And the Apple file has the applinks paths
  And assetlinks.json names com.nakamadevs.atode with the three Play certificates and no other
  And /app/oauth/android answers the safe page with no-store
  And an app-bound challenge with a made-up assertion gets 403
```

Proof: deployed.

```gherkin
Scenario: GH22-AC18 Sign in on the owner's real phones
  Given a signed build of the app on the owner's iPhone and Android phone
  When the owner signs in with a passkey and, as a second test, with GitHub
  Then each phone syncs a link and shows in the device list
  And the record has the origin that the Android device sent, and its Android version
  And the owner revokes one phone in the web app and that phone asks for sign-in again
```

Proof: manual by the owner, with screenshots.

```gherkin
Scenario: GH22-AC19 Show one line for the current connection
  Given the sync screen opens
  When sync is off, or a pasted token, a passkey sign-in, or a GitHub sign-in is saved
  Then the first line of the screen is one of these, with the host of the server:
    | Sync is off.                                          |
    | Connected to <host> with a saved token.               |
    | Signed in with a passkey as <name>, on <host>.        |
    | Signed in with GitHub as <name>, on <host>.           |
  And the screen shows no other line about the connection
```

Proof: widget test.

```gherkin
Scenario: GH22-AC20 Name the passkey host when the sheet ends with no passkey
  Given the server sends the relying party ID <rpId>
  When the passkey sheet ends with an error
  Then the app shows the message for the code of the error, with <rpId>:
    | canceled | The sign-in stopped. If iOS showed no passkey, this phone has none for <rpId>. Make one in the Atode web app, or use a token. |
    | other    | No passkey for <rpId> on this phone. Make one in the Atode web app, or use a token.                                         |
  And it stores nothing
```

Proof: unit with a fake passkey API.

iOS does not let the app tell a cancel from "no passkey" (see
[What iOS tells the app](#what-ios-tells-the-app)), so the cancel message
names both causes.

```gherkin
Scenario: GH22-AC21 Say why a sign-in did not work on Android
  Given the app runs on Android and the server is <host>
  When the platform ends the sign-in with a code
  Then the app shows the message for the code:
    | canceled    | The sign-in stopped. If Android showed no passkey, this device has none for <host>. Make one in the Atode web app, or use a token. |
    | noPasskey   | No passkey for <host> on this device. Make one in the Atode web app, or use a token.              |
    | unsupported | This device cannot use passkeys here. Use a token.                                               |
    | unverified  | This sign-in needs the app from Google Play and a server that is set up for it. Use a token for <host>. |
    | failed      | The passkey sign-in did not work. Try again, or use a token.                                     |
  And it stores nothing
```

Proof: unit with a fake passkey API and a fake browser, and the sheet of the
emulator in GH22-AC16. For GitHub, `canceled` shows "You stopped the
sign-in.", and `unverified` has the same message as in the table.

## Configuration

| Variable | Value for production | Who gives it |
|---|---|---|
| `ATODE_IOS_APP_IDS` | `SZP43QR59Q.com.nakamadevs.atode` | Given (owner, 2026-12-14) |
| `ATODE_ANDROID_APPS` | `com.nakamadevs.atode=` and the three Play app signing certificates, with `+` between them: `E4:68:B0:D2:0C:50:92:F5:8D:0F:12:E3:AF:1F:4E:0B:F5:E4:05:C7:DA:62:99:82:ED:4C:19:10:7B:B2:45:46`, `18:09:68:8F:88:17:91:4C:4B:8F:CA:83:08:47:BD:1C:22:82:81:59:F4:5E:00:1A:B8:BE:4D:C5:48:7F:DB:4E`, `2C:13:2A:BE:A7:AC:49:C6:D5:1F:B8:99:F2:20:FD:FA:FB:8F:99:D0:C3:D4:15:07:27:F6:F4:E0:4F:0F:23:79` | Given (coordinator, 2026-12-28, from Play Console) |
| `ATODE_IOS_PASSKEY_ORIGINS` | the origin that GH22-AC1 records for iOS. Empty refuses every iOS sign-in and logs the signed origin | Agent, from GH22-AC1 |
| `ATODE_PASSKEY_ORIGINS` | Empty. Android does not use it: the origins come from `ATODE_ANDROID_APPS` | - |

None of these values is a secret. They go in `deploy/compose.yaml`.

The upload key is not in `ATODE_ANDROID_APPS`: no install has it. Its
fingerprint is `46:36:AB:C9:01:A8:76:AE:91:5D:93:28:A8:C2:1F:8A:88:79:72:5C:7A:B2:53:F5:64:A7:7B:2E:01:83:B8:4A`,
and `scripts/mobile-bundle.sh` checks it. It is a PKCS12 keystore, alias `upload`, RSA 4096, subject
`CN=Atode, O=NakamaDevs`, valid until 2056-12-06. It is only in the
1Password vault `prj_nakamadevs_homelab`: the document "Atode Android
upload keystore" and the password item "Atode Android upload keystore
password". The repository holds only the fingerprint. A signing step reads
both from 1Password, and keeps no copy after the build.

## What needs the owner

| Item | Needed by | Why an agent cannot do it |
|---|---|---|
| The Play app signing fingerprints (done, 2026-12-28) | GH22-AC1, AC4, AC17, AC18 | Only the owner's Play Console shows them |
| An iPhone and an Android phone, each with a screen lock and a password manager | GH22-AC1, AC18 | Real authenticators. Simulators and emulators do not prove the origin |

## Risks

- **The iOS origin may be the web origin.** Then the server cannot tell the
  iOS app from a page on `atode.nakamadevs.com` by the origin. A script
  that runs on our host (an XSS defect) could then ask for an
  `atode-ios` challenge and get a device session. The same script could
  already act with the web session of the person, so the new exposure is
  that the session lasts longer and survives a sign-out of the web app.
  The rule in GH22-AC6 (no web session cookie on the request) closes the
  easy path only. App Attest would close it fully, and is not in scope.
- **The Android key binds everything.** A key upgrade in Play changes the
  origin and the App Link. A new upload key does not. The server list must have
  every certificate in use before a build with it ships.
- **Apple's file cache.** A change to the Apple file can take up to a day
  to reach phones. Developer mode on the development build avoids the
  cache for the spike only.
- **App Store rules.** Guideline 5.1.1(v) asks for account deletion in an
  app with accounts. Guideline 4.8 is about third-party sign-in, and the
  app shows a GitHub button. Neither applies to internal TestFlight. A
  public listing must check both. A public listing is out of scope (v2).
- **Minimum OS versions.** The `https` callback needs a recent iOS and a
  recent Chrome (see GH22-AC2). Older phones use the passkey path or the
  token.

## Validation plan

1. Spike: GH22-AC1 (owner's phones) and GH22-AC2 (simulator and
   emulator). The record goes to `docs/research/`.
2. Server tests first: GH22-AC3 to AC10, each test failing before the code.
3. App tests first: GH22-AC11 to AC15.
4. E2E: GH22-AC16 on the emulator and on the simulator.
5. Deploy, `mise run smoke`, and `mise run e2e:deployed`: GH22-AC17.
6. Owner: GH22-AC18.

Releases: a server minor version, and a mobile minor version after #20.
Not automatic: GH22-AC1, AC2, and AC18.

## Order with other issues

- #19 and #20 come first. #20 builds the secure store and "Use a token
  instead".
- The server part (Part B) does not wait for the app. It can ship before
  #20, without the iOS origin rule of GH22-AC5.
- GH22-AC5 waits for GH22-AC1.
