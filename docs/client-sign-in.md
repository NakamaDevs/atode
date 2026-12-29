# Client sign-in: the browser hand-off

This page is for the authors of Atode clients: the Chrome extension, the
CLI, the Alfred workflow (#28), the desktop app (#30), the local MCP
server, and the phone apps (#22). The spec is
[specs/gh-53-client-sign-in.md](specs/gh-53-client-sign-in.md). The page
for people is [passkeys.md](passkeys.md).

A client never shows a sign-in form and never sees a passkey. It opens the
sign-in page of the server in a browser, and gets a one-time code back. It
trades the code for a device session ([#54](specs/gh-54-refresh-tokens.md)).
This is the OAuth 2.0 authorization code flow with PKCE for a public
client ([RFC 7636](https://www.rfc-editor.org/rfc/rfc7636),
[RFC 8252](https://www.rfc-editor.org/rfc/rfc8252)). The server is the
only authorization server: no vendor is in the path.

## The clients

`packages/atode_server/lib/src/handoff/client_registry.dart` holds the
list. A client is public: it has no secret.

| `client_id` | Redirect URI | Name on the page |
|---|---|---|
| `atode-chrome-extension` | `https://<extension id>.chromiumapp.org/oauth` | Chrome extension |
| `atode-cli` | `http://127.0.0.1:<port>/callback` or `http://[::1]:<port>/callback` | Command line |
| `atode-alfred` | the same loopback forms | Alfred |
| `atode-desktop` | the same loopback forms | Desktop app |
| `atode-mcp-local` | the same loopback forms | MCP server |

The server compares the whole redirect URI. It accepts no other path, no
query, no fragment, and no host name such as `localhost`. The port is the
one that the client listens on, 1 to 65535.

The extension ID must be in `ATODE_EXTENSION_IDS` on the server, comma
separated. The `key` in `apps/chrome_extension/web/manifest.json` fixes
the ID of our extension: `hcmmleoimidfhekojfiemiehkocohfod`.
`deploy/compose.yaml` and the local stack set it. The private key of that
`key` is not kept. The ID does not need it.

To add a client kind, add a row to the registry, with a test, and a row to
this table.

## The flow

```mermaid
sequenceDiagram
    participant C as Client
    participant B as Browser
    participant S as Atode server
    C->>C: make a verifier, a challenge, and a state
    C->>B: open /oauth/authorize
    B->>S: GET /oauth/authorize
    S-->>B: the sign-in page (names the client)
    B->>S: passkey, or GitHub and "Allow"
    S-->>B: redirect to the redirect URI with code, state, iss
    B->>C: the redirect
    C->>S: POST /oauth/token with the code and the verifier
    S-->>C: a device session
```

### 1. Open the sign-in page

```text
GET <server>/oauth/authorize
    ?response_type=code
    &client_id=atode-cli
    &redirect_uri=http://127.0.0.1:53127/callback
    &state=<random, 1 to 512 printable characters>
    &code_challenge=<base64url of SHA-256 of the verifier, 43 characters>
    &code_challenge_method=S256
    &label=<the name in the device list, at most 100 characters>
    &installation_id=<optional, 8 to 64 characters of A-Z a-z 0-9 _ ->
```

- The verifier is 32 random bytes or more, as 43 to 128 characters of
  `A-Z a-z 0-9 - . _ ~`. Keep it in the client. It never goes in a URL.
- `label` is what the person sees in the device list, for example
  "Chrome on macOS".
- `installation_id` is a random value that the client makes one time and
  keeps. With it, a second sign-in of the same installation reuses its row
  in the device list and ends its older tokens. It is not a secret.

A request with an unknown client or a redirect URI that does not match
gets `400` and a page. The server never redirects to a URI that it does
not trust. When the redirect URI is good and another parameter is not, the
server redirects with `error=invalid_request` or
`error=unsupported_response_type`. A request lives 10 minutes. One address
can have 5 open requests; the next one gets `429` with `Retry-After`. A new
request of the same browser ends its earlier one. Open the URL as a page:
a request with a `Sec-Fetch-Dest` header that is not `document` gets `400`.

Use the address that the server has now. A client with an old address
(`https://atode-hdd.exe.xyz/`) follows a redirect to the new host, and the
answer then names the new host in `iss`. Your check in step 3 refuses it.

### 2. The person signs in

The page shows the client name, the label, and where the code goes. The
person selects "Allow with a passkey", or "Sign in with GitHub" and then
"Allow" on a consent page. "Deny" ends the request.

A person with no account can use an invite on the same page
([#110](specs/gh-110-handoff-sign-up.md)). They make a passkey, save the
recovery code, and select "Allow" on the consent page. A client does nothing
for this: the redirect and the code are the same. If the client stops
waiting first, the account stays, and the person signs in with the new
passkey.

### 3. Read the redirect

```text
<redirect_uri>?code=<one-time code>&state=<your state>&iss=<server origin>
<redirect_uri>?error=access_denied&state=<your state>&iss=<server origin>
```

Check all three before the exchange:

1. `state` is the value that you sent. Compare in constant time.
2. `iss` is the origin of the server that you opened
   ([RFC 9207](https://www.rfc-editor.org/rfc/rfc9207)).
3. There is no `error`. `access_denied` means that the person selected
   "Deny" or is not invited. Any other error is a defect in the client.

On any failure, store nothing.

### 4. Trade the code

```text
POST <server>/oauth/token
Content-Type: application/x-www-form-urlencoded

grant_type=authorization_code&code=<code>&code_verifier=<verifier>
&redirect_uri=<the same URI>&client_id=<the same id>
```

The answer is JSON with `Cache-Control: no-store`:

```json
{
  "access_token": "atode_at_...",
  "refresh_token": "atode_rt_...",
  "token_type": "Bearer",
  "expires_in": 3600,
  "account_name": "Ada"
}
```

The pair is a device session of #54: store it as a `DeviceCredential` and
refresh it through `DeviceAuth`. A code works one time, for 60 seconds. A
wrong verifier, redirect, or client answers `400` with
`{"error":"invalid_grant"}`, and the code is dead. A second use of a code
also revokes the device that the first use made.

### 5. Sign out

```text
POST <server>/oauth/revoke
Content-Type: application/x-www-form-urlencoded

token=<the refresh token, or the access token>
```

The device and all its tokens end. The answer is `200`, also for a token
that the server does not know ([RFC 7009](https://www.rfc-editor.org/rfc/rfc7009)).

`GET <server>/.well-known/oauth-authorization-server` names these
endpoints ([RFC 8414](https://www.rfc-editor.org/rfc/rfc8414)).

## Use the shared code

`package:atode_client` has the client half. A Dart client writes none of
the steps above:

```dart
final request = HandoffRequest.create(
  serverUrl: 'https://atode.nakamadevs.com/',
  clientId: HandoffClients.cli,
  redirectUri: 'http://127.0.0.1:$port/callback',
  label: 'atode on my-laptop',
  installationId: installationId,
);
openInBrowser(request.authorizeUrl);
// ... the redirect arrives ...
final code = request.readRedirect(redirectedUri); // throws HandoffException
final result = await request.exchange(code, postForm);
await credentials.write(result.credential);
```

- `readRedirect` does the three checks of step 3.
- `HandoffException.failure` is `denied`, `failed`, or `network`.
- `request.toJson()` and `HandoffRequest.fromJson` keep a pending request
  across a restart. The extension uses them, because its worker can stop
  while the sign-in window is open. Keep the JSON in memory or in session
  storage: it holds the verifier.
- `revokeDevice(serverUrl, token, postForm)` is step 5.

### A loopback client

`packages/atode_cli/lib/src/sign_in/browser_sign_in.dart` is the example:

1. Bind `127.0.0.1` on port 0, and read the port.
2. Open the authorize URL. Print it too, for a person whose browser did
   not open.
3. Answer `404` on every path but `/callback`, and keep waiting.
4. Answer the browser with a short text page before the exchange.
5. Stop after 5 minutes.

Bind the literal address `127.0.0.1`, not `localhost` and not `0.0.0.0`.

### The Chrome extension

`apps/chrome_extension/lib/src/sign_in_commands.dart` is the example. The
options page calls `chrome.identity.launchWebAuthFlow` with the authorize
URL. Chrome opens a window on the server, and gives the redirect back when
the window reaches `https://<id>.chromiumapp.org/oauth`. The window is a
page of the server, so a passkey works there. The build does not ask for a
passkey in an extension page. That path works, but it needs a host
permission and the extension origin on the origin list of the server
([spike record](research/2026-12-10-passkey-spike.md)).

The extension has no host permission, so it calls `/oauth/token` and
`/oauth/revoke` as a page of another origin. The two routes answer with
`Access-Control-Allow-Origin: *`. They use no cookie, and each call needs
a secret in its body.

## Passkeys inside an app

A phone app can call the passkey routes directly, with the passkey API of
the system. The relying party ID is the host of the public origin:
`atode.nakamadevs.com` in production. The server answers
`/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json`
from `ATODE_IOS_APP_IDS` and `ATODE_ANDROID_APPS`. The passkey origins of
the iOS app come from `ATODE_IOS_PASSKEY_ORIGINS`. Those of the Android app
are the key hashes of the certificates in `ATODE_ANDROID_APPS`. They work
only for a challenge of that app, not for a page.

The app sends its `client_id`, `atode-ios` or `atode-android`, in both
calls. It sends no `Origin` header and no cookie. The answer has a device
session in the body, and sets no cookie (#22).

| Route | Body | Answer |
|---|---|---|
| `POST /auth/passkey/options` | `{"purpose":"sign-in"}`, with `"handoff":true` on the sign-in page of a hand-off, or `client_id` in an app | `challenge`, `rpId`, `timeout`, `userVerification` |
| `POST /auth/passkey/options` | `{"purpose":"register"}` with `invite` and `displayName` (and `"handoff":true` on the sign-in page of a hand-off), or `recoveryCode`, or a web session | the creation options |
| `POST /auth/passkey/register` | `clientDataJSON`, `attestationObject`, `label`, and `"handoff":true` in a hand-off | `ok`, `newAccount`, and a `recoveryCode` one time. In a hand-off, also `next`, the path of the consent page, and no cookie |
| `POST /auth/passkey/sign-in` | `id`, `clientDataJSON`, `authenticatorData`, `signature`, `userHandle`, and in an app `client_id`, `label`, `installation_id` | `ok`, and the web session cookie or a hand-off `redirect`. In an app, the device session |

All binary fields are base64url with no padding. A challenge works one
time, for 5 minutes. A challenge of an app never gives a cookie, and a
challenge of a page never gives a device session.

## Rules for every client

- Never put a token, a code, or a verifier in a log, an error message, a
  URL that you build, or a file that is not the vault.
- Never show the access token or the refresh token in a page.
- Keep the token path as a fallback only where the client has no browser.
- A client that the person revokes in the web app fails at its next call.
  Send the person to sign in again.

## What is checked, and what is not

- Unit and integration tests cover each rule above
  (`packages/atode_server/test/integration/passkey_sign_in_test.dart`,
  `packages/atode_client/test/browser_handoff_test.dart`).
- The E2E `e2e/scenarios/gh53_sign_in_test.dart` runs the extension and the
  CLI against a local server, with the virtual authenticator of Chrome.
- A real authenticator (Touch ID, a phone with a QR code, a security key)
  is checked by hand. An automatic test cannot do it.
