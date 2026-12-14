# iOS app: encryption record for export compliance

Issue: [#21](https://github.com/NakamaDevs/atode/issues/21). Audit date:
2026-12-14.

This record states which encryption the iOS app and its Share Extension
contain and use, with the evidence for each statement. It is input for the
owner's export compliance answer. It is not that answer, and it is not
legal advice. No agent gives the answer to Apple.

The record has two parts. [After the change](#after-the-change-fd79dfd)
is the state of the app now. The other sections are the audit of commit
`8e1ea0d`, before the change. They stay as the reason for the change.

Each statement has one of three labels:

- **Verified**: a command in this record showed it.
- **Not found**: a search found nothing. The record says what the search
  can miss.
- **Not checked**: nobody looked, or the check was not possible here.

## After the change (`fd79dfd`)

The owner read the audit and decided on 2026-12-14:

1. `ITSAppUsesNonExemptEncryption`: "Please set as NO for now".
2. The App Store in France: "No".
3. "Move the HTTPS calls to URLSession with cupertino_http, if there's no
   documented issues by using it". Android stays supported, with one way
   to make a call in the code.

Commit `fd79dfd` does it (spec: GH21-AC12 to AC17 in
`docs/specs/gh-21-testflight.md`).

| Statement | Label | Evidence |
|---|---|---|
| The `Info.plist` of the app has `ITSAppUsesNonExemptEncryption` = `false` | Verified | `scripts/test_mobile_ios_plist.py`, and the inventory of the new archive |
| On iOS each call to the server goes through `URLSession` | Verified in the source and on the simulator | `apps/mobile/lib/src/transport.dart` and `apps/mobile/test/transport_test.dart`. The ClientHello test below |
| The app sends the ClientHello of the Apple clients, and not the one of `dart:io` | Verified on the simulator | Shapes `fb2f8823b76f` and `b4936095057e`, on a port that only the app used. Safari and `nscurl` send the same two: `URLSession` tries one more time with a fallback value. Before the change the app sent `0131f9b2852a` |
| The calls still work | Verified | `mise run mobile:e2e:sync ios` and `mise run mobile:e2e:sync android` pass with a local server |
| The request is the request of `serverpod_client` | Verified | The contract test in `packages/atode_client/test/transport_client_test.dart` |
| BoringSSL is still in `Flutter.framework` | Verified | The inventory: the same engine binary (same SHA-256). Each Flutter app has it |
| The app snapshot still has the `dart:io` TLS classes | Verified | Strings `_SecureFilterImpl` and `serverpod_client_io.dart`. The generated client makes a `dart:io` client that no call uses |
| `google_fonts`, the only other package with an HTTP client, makes no call | Verified before, not checked again | `atode_theme` refuses each font download (GH60-AC13) |
| The signed archive of the CI build has the same libraries, imports, engine UUID, and Dart code marks as the unsigned archive | Verified | Release run 49362636486, build 0.5.0 (5801). Only the build number, the signature, and each SHA-256 differ. `crypto-inventory-signed-archive.txt` |
| App Store Connect has the answer | Verified | The same run printed `usesNonExemptEncryption=False`, `processingState=VALID`, and `internalBuildState=IN_BETA_TESTING` |
| A real device sends the ClientHello of `URLSession` | Not checked | The ClientHello test ran on the simulator only |

So the calls of the iOS app now use the TLS of iOS: Apple's first row. The
copy of BoringSSL in the Flutter engine is in the binary, and the app's
calls do not use it. Whether that copy matters for the answer is the
owner's judgment. The owner gave the answer `NO`.

`cupertino_http` 3.2.0 (2026-11-30) has 6 open issues in `dart-lang/http`
on 2026-12-14. None is about a plain HTTPS POST: they are about
WebSocket, a cookie error message, a shared session, and
`badCertificateCallback`, which the app does not use.

Limits of the change:

- `TransportClient` copies the call logic of `serverpod_client` 3.4.13.
  A contract test compares the two. Serverpod 4 has `httpClientOverride`
  on the generated client, and #63 replaces the class with it.
- Android keeps `dart:io` and BoringSSL. This record does not cover the
  Android app (#67).
- The Chrome extension, the CLI, the web app, and the desktop app do not
  change.

Evidence: `evidence/mobile-ios-url-session-2026-12-14/`. The archive is
again iOS Release arm64, 0.5.0 build 1, **not signed**, not uploaded.

## Result in short (audit of `8e1ea0d`)

1. **Verified: the app's HTTPS does not use the TLS of iOS.** The Serverpod
   client uses `dart:io`. The TLS library of `dart:io` is BoringSSL, and it
   is inside `Flutter.framework` of the app. On 2026-12-14 the agent of
   #21 wrote: "The app uses only HTTPS through the OS and SHA hashing,
   which are exempt." The first part of that statement is not correct.
2. **Verified: the app has its own copy of standard algorithms.** BoringSSL
   in the app has TLS 1.2 and 1.3, AES-GCM, ChaCha20-Poly1305, X25519,
   ECDSA, and RSA. These are standards of the IETF and NIST.
3. **Not found: a proprietary or unpublished algorithm.** See
   [Proprietary encryption](#proprietary-encryption).
4. **Verified: the token is in the Keychain of iOS.** That is encryption
   of the operating system.
5. **Verified: the Share Extension imports no crypto and no network
   function.**
6. **Not checked: a signed archive and a real device.** The archive of this
   audit has no signature. See [Not checked](#not-checked).

## What Apple asks

Read on 2026-12-14.

Apple's reference table,
[Export compliance documentation for encryption](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption):

| Encryption algorithm in use | Required documentation |
|---|---|
| "Your app uses encryption limited to that within the Apple operating system" | "No documentation required in App Store Connect." |
| "Your app uses an industry standard algorithm, not provided within the Apple operating system" | "Upload your French encryption declaration in App Store Connect." |
| "Your app uses proprietary encryption algorithms not accepted by international standard bodies (such as IEEE, IETF, or ITU)" | CCATS, and the French encryption declaration |

Apple's footnote: "French encryption declaration form is only required if
you're distributing your app on the App Store in France."

Apple's developer article,
[Complying with Encryption Export Regulations](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations),
on the `ITSAppUsesNonExemptEncryption` key: "Set the value to `NO` if your
app—including any third-party libraries it links against—doesn't use
encryption, or if it only uses forms of encryption that are exempt from
export compliance documentation requirements. Otherwise, set it to `YES`."
The same article gives `URLSession` as its example of encryption that is
built into the operating system.

The
[overview](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance)
says that the developer is responsible for the review of the US Export
Administration Regulations, and that an exempt app can still need a
year-end self-classification report to the US government.

## Where the evidence puts the app

| Apple's row | Evidence | Label |
|---|---|---|
| Encryption of the operating system | The Keychain (`SecItem*`), and CryptoKit and `SecKey*` in the secure storage plugin | Verified: used for the token. The CryptoKit path is linked but the app does not turn it on |
| Industry standard algorithm, not from the operating system | BoringSSL in `Flutter.framework`, used for each HTTPS call to the Atode server | Verified |
| Proprietary algorithm | None | Not found |

So the evidence does not support the first row alone. It supports the
second row. By Apple's table, the second row needs the French declaration
only for distribution on the App Store in France. The first build goes to
TestFlight internal testing only.

The audit did not decide these points. They are the owner's. For the
first two, see the decisions in
[After the change](#after-the-change-fd79dfd):

- which answers the owner gives in App Store Connect, and the value of
  `ITSAppUsesNonExemptEncryption`;
- whether the app will be on the App Store in France;
- the US side: the classification under the Export Administration
  Regulations and the year-end self-classification report.

One technical option changes the result. If the app made its HTTPS calls
through `URLSession` (for example with `package:cupertino_http`), its TLS
would be the TLS of iOS. BoringSSL would still be in `Flutter.framework`,
but the app would not use it for its calls. That is a product change with
its own tests. The audit did not make it. Commit `fd79dfd` made it later.

## What was built

| Item | Value |
|---|---|
| Commit | `8e1ea0d554e48c94ed27f5c7a9b300c71da04be4` (`main` on 2026-12-14), a clean checkout |
| App | `com.nakamadevs.atode` 0.5.0, build number 1 |
| Archive | iOS Release, arm64, **not signed**, not uploaded |
| Flutter | 3.50.2, framework `7ba05ddf9b7`, engine `243fd893673d44defeb76ee3f6d310a5f386b419` |
| Dart | 3.14.2 |
| BoringSSL | revision `c7eb007fd10627f1abb41a3e368b85e24cd20af9` (`dart_boringssl_rev` in the `DEPS` file of the Flutter SDK) |
| Xcode | 27.2 (27B52) on macOS 27.2.1 |
| CocoaPods | None. The project has no Podfile. The plugins come through Swift Package Manager |
| Serverpod | `serverpod_client` 3.4.13 and `serverpod_serialization` 3.4.13 in the app. The server uses `serverpod` 3.4.13 |
| Other packages | `http` 1.6.0, `crypto` 3.0.8, `flutter_secure_storage` 11.2.0, `flutter_secure_storage_darwin` 0.4.3, `web_socket_channel` 3.0.3, `uuid` 4.6.0, `google_fonts` 9.0.0, `objective_c` 9.6.4 |

The archive command is the one of `scripts/mobile-testflight.sh`, with
signing off and with no upload:

```sh
cd apps/mobile
mise exec -- flutter pub get --enforce-lockfile --suppress-analytics
mise exec -- flutter build ios --release --config-only --no-codesign \
  --build-name 0.5.0 --build-number 1 --suppress-analytics
cd ../..
xcodebuild -workspace apps/mobile/ios/Runner.xcworkspace -scheme Runner \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath <folder>/Atode-unsigned.xcarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= archive
```

This Mac has no signing identity (`security find-identity -v -p
codesigning` lists 0). The project file did not change.

The inventory command:

```sh
scripts/mobile-ios-crypto-inventory.sh <folder>/Atode-unsigned.xcarchive
```

Its output for this archive is
`evidence/mobile-export-audit-2026-12-14/crypto-inventory-unsigned-archive.txt`,
with the SHA-256 of each binary.

## Binaries in the archive

| Binary | What it is | Crypto in it |
|---|---|---|
| `Runner` | The Swift host and the plugins, linked into one file | Imports from `Security`, `CryptoKit`, and `LocalAuthentication`. No TLS import |
| `Frameworks/App.framework/App` | The Dart code, compiled | SHA-256 and SHA-1 in Dart (hash functions). No cipher |
| `Frameworks/Flutter.framework/Flutter` | The Flutter engine with the Dart runtime | BoringSSL. Imports 8 symbols from `Security` for certificate trust and random numbers |
| `Frameworks/objective_c.framework/objective_c` | Support code of `package:objective_c` | None |
| `PlugIns/ShareExtension.appex/ShareExtension` | The Share Extension | None |

A release binary has no names for its local functions. So a search of the
names in the binary finds nothing, and that result proves nothing. This
audit uses three other sources:

- **Imported symbols.** The loader needs them, so they are always in the
  binary. `nm -um` lists them with their framework.
- **Strings.** BoringSSL keeps its source paths and the names of the
  cipher suites as text.
- **The dSYM of the archive.** It has the names and addresses of the local
  functions. Its UUID is the UUID of the binary.

## Encryption paths

### HTTPS to the Atode server

Verified, in four steps.

1. **Source.** `apps/mobile/lib/src/server_connection.dart` opens a
   Serverpod `Client`. `serverpod_client` 3.4.13 makes each call in
   `lib/src/serverpod_client_io.dart` with `HttpClient` of `dart:io`. No
   first-party file and no locked package uses `cupertino_http` or
   `URLSession`.
2. **Compiled Dart.** The app snapshot has the strings
   `package:serverpod_client/src/serverpod_client_io.dart` and
   `_SecureFilterImpl`, the `dart:io` class that calls the TLS library.
   The dSYM of the snapshot names `_RawSecureSocket.connect` and
   `_SecureFilterImpl.handshake`.
3. **The engine.** `Flutter.framework/Flutter` imports no `URLSession`,
   `Network.framework`, Secure Transport, or CommonCrypto symbol. It has
   154 strings with a path under `third_party/boringssl/src/` and 42
   strings that name a TLS cipher suite. Its dSYM has the same UUID
   (`4C4C444F-5555-3144-A1AD-617E685FE335`) and names `SSL_do_handshake`,
   `SSL_read`, `SSL_write`, `EVP_aead_aes_128_gcm`, `EVP_aead_aes_256_gcm`,
   `EVP_aead_chacha20_poly1305`, `X25519`, and 1,116 symbols in the
   `bssl::` namespace. It also names `dart::bin::SSLFilter::Handshake`,
   the link from `dart:io` to BoringSSL.
4. **A synthetic HTTPS call.** See the next section.

From the `Security` framework the engine imports only
`SecTrustCreateWithCertificates`, `SecTrustGetTrustResult`,
`SecPolicyCreateSSL`, `SecCertificateCreateWithData`,
`SecTrustSetAnchorCertificates`, `SecTrustSetAnchorCertificatesOnly`,
`SecRandomCopyBytes`, and `kSecRandomDefault`. So iOS decides whether the
server certificate is trusted, and iOS gives random bytes. The handshake
and the encryption of the data are in BoringSSL.

### The synthetic HTTPS call

A TLS library sends its own list of cipher suites and extensions in its
first message, the ClientHello. `scripts/tls_client_hello.py` records that
message on `127.0.0.1` and closes the connection. It has no certificate
and no key, so no handshake completes and no data goes out.

| Client | Shape of the ClientHello |
|---|---|
| The Dart SDK 3.14.2 on macOS, with `HttpClient` of `dart:io` | `0131f9b2852a` |
| Atode 0.5.0, the simulator build of `8e1ea0d`, from the sync screen | `0131f9b2852a` |
| Safari on the same simulator (iOS 27.2) | `fb2f8823b76f` |
| `nscurl` on macOS 27.2.1 (`URLSession`) | `fb2f8823b76f` |

The app sends the ClientHello of `dart:io`. It does not send the
ClientHello of the Apple clients. The Apple clients send GREASE values and
the ALPN extension with `h2`, and the app sends neither. The full records
are in `evidence/mobile-export-audit-2026-12-14/tls-client-hello.jsonl`.

How to run it again:

```sh
python scripts/tls_client_hello.py 48443 /tmp/hello.jsonl &
# The Dart SDK:
dart run evidence/mobile-export-audit-2026-12-14/tls-probe.dart https://127.0.0.1:48443/
# URLSession on the Mac:
nscurl https://127.0.0.1:48443/
# Safari on the booted simulator:
xcrun simctl openurl <device> https://127.0.0.1:48443/
# The app: install the zip of `mise run mobile:package:ios`, start the app, then
MAESTRO_ATODE_TOKEN=synthetic-probe-not-a-real-token-0000000000 \
  maestro --device <device> test -e SERVER_URL=https://127.0.0.1:48443/ \
  -e 'EXPECT=Could not reach the server\.' apps/mobile/maestro/sync_connect.yaml
```

The token in that command is a made-up text. The call used no account and
no real token. One more connection reached the port during the runs: a
plain `GET /` with the user agent `Go-http-client/1.1`. It also came with
the app not installed, so it is a tool on the Mac and not the app.

Limit: the app in this test was a debug build on the simulator. The
Release arm64 build has the same Dart code and the same engine version,
but a different engine binary. Steps 1 to 3 cover the Release binary.

### The Keychain

Verified in the source and in the imports.

- `apps/mobile/lib/src/secure_storage_area.dart` keeps the sync settings
  with the token, and the access token of the device session, in
  `flutter_secure_storage`. The option is
  `KeychainAccessibility.first_unlock_this_device`.
- `Runner` imports `SecItemAdd`, `SecItemCopyMatching`, `SecItemUpdate`,
  and `SecItemDelete`. iOS encrypts Keychain items.
- `flutter_secure_storage_darwin` 0.4.3 also has code that encrypts a
  value with AES-GCM of CryptoKit and wraps the key with `SecKey` (ECIES).
  That code runs only with its option `useSecureEnclave`. The app does not
  set that option. `Runner` imports these functions because the plugin is
  linked. They are functions of iOS.

Not checked: a run on a device that shows which of these functions the app
calls.

### Hash functions

- `package:crypto` 3.0.8 is Dart code. The app snapshot has
  `package:crypto/src/sha256.dart`. `google_fonts` uses SHA-256 for the
  hash of a font file, and `uuid` and `web_socket_channel` use SHA-1.
- `packages/atode_client/lib/src/browser_handoff.dart` uses SHA-256 for a
  PKCE challenge. The app snapshot has no string of that file, so the
  mobile app does not contain it.

These are hash functions. They are standard, and they are not from the
operating system. They do not encrypt data.

### Random numbers

`Flutter.framework` imports `SecRandomCopyBytes` from iOS. The app
snapshot has no string for `Random.secure`.

### The Share Extension

Verified. `ShareExtension` links Foundation, UIKit, CoreFoundation, the
Swift libraries, `libobjc`, `libSystem`, and `libc++`. It links no Flutter
framework. It imports no symbol from `Security`, `CryptoKit`, CommonCrypto,
`Network`, or `CFNetwork`, and no `URLSession` symbol. Its one source file,
`apps/mobile/ios/ShareExtension/ShareViewController.swift`, writes a JSON
file to the App Group folder. It makes no network call, and it does not
read the token.

### Proprietary encryption

Not found.

- The first-party Dart code of the app (`apps/mobile/lib`, and the
  packages `atode_client`, `atode_core`, `atode_local`, `atode_sync`, and
  `atode_theme`) has no cipher, no key exchange, and no signature code.
  The search was for `encrypt`, `decrypt`, `cipher`, `AES`, `Hmac`, and
  the names of the usual crypto packages.
- The two Swift files of the app and the one of the extension import no
  crypto framework.
- `apps/mobile/pubspec.lock` has no `pointycastle`, `encrypt`,
  `cryptography`, `sodium`, or `sqlcipher` package. The app snapshot has
  no string of the first three.

What this search can miss: an algorithm under a name that the search did
not use, in a package that the app compiles. Nobody read each line of each
locked package.

## Not checked

- **The signed archive.** Only the release workflow can sign. Signing adds
  the signature, the entitlements, and the provisioning profile. It does
  not compile the code again, so the libraries and the imports are
  expected to be the same, but the SHA-256 of each binary changes. To
  check it, run `scripts/mobile-ios-crypto-inventory.sh` on the archive of
  the release job, and compare the libraries, the imports, and the UUIDs
  with the saved output. Since 2026-12-14 the testflight job prints that
  inventory in its log before the upload (GH21-AC18), and it stops if the
  app has no `URLSession` client. The first comparison is in
  [After the change](#after-the-change-fd79dfd): no difference in the
  libraries or the imports.
- **The build that CI makes.** CI uses a hosted macOS runner. Its Xcode can
  differ from the Xcode of this audit. The Flutter and Dart versions are
  pinned, so the engine and BoringSSL are the same.
- **A real device.** The ClientHello test ran on the simulator, with a
  debug build.
- **WebSocket.** The app snapshot has `WebSocket` strings from
  `serverpod_client`. The mobile app does not open a streaming connection
  in its own code. A run did not confirm that. A secure WebSocket of
  `dart:io` would use the same BoringSSL.
- **The Android app.** It is not in this audit (#67).
- **The questions of App Store Connect.** Nobody opened the form, so the
  result that Apple shows for these facts is not known.
- **US export rules.** The classification under the Export Administration
  Regulations and the year-end self-classification report are not
  assessed here.
