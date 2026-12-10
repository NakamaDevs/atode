# Passkey spike for GH-53 (2026-12-10)

Issue: [#53](https://github.com/NakamaDevs/atode/issues/53).
Spec: [gh-53-client-sign-in.md](../specs/gh-53-client-sign-in.md), criteria
GH53-AC1 to AC4.

The spike asked four questions before the build. Three have an answer.
The phone step moved to
[#22](https://github.com/NakamaDevs/atode/issues/22).

## Result

| Criterion | Question | Result |
|---|---|---|
| GH53-AC2 | Does an independent library accept our test authenticator? | Yes, for ES256 and RS256 |
| GH53-AC4 | Does our check accept a real browser? | Yes for Chrome's virtual authenticator. Real devices are a manual step for the owner |
| GH53-AC1 | Does a passkey work in the extension's sign-in window? | Yes. The fallback also works |
| GH53-AC3 | What origin do the phones send? | Not done. Moved to #22 |

The extension uses `chrome.identity.launchWebAuthFlow` with a page of our
host. No extension origin is necessary on the server's origin list.

## The code under test

`packages/atode_server/lib/src/passkeys/webauthn.dart` does the checks of
WebAuthn Level 3 sections 7.1 and 7.2 for `none` attestation. It uses
`cbor` 6.5.4 and `pointycastle` 4.0.0. `test/webauthn_test.dart` has one
test for each refusal (38 tests).

## GH53-AC2: an independent check of the test authenticator

Our tests use a software authenticator
(`test/test_tools/soft_authenticator.dart`). If it and our check had the
same error, the tests would still pass. So a second library checked its
output: [py_webauthn](https://github.com/duo-labs/py_webauthn) 3.0.1
(published 2026-09-25), in a temporary Python environment. It is not a
dependency of the repository.

Output:

```text
py_webauthn 3.0.1
ES256 registration accepted: fmt=none, backed_up=True, device_type=CredentialDeviceType.MULTI_DEVICE; our stored key equals the library's key: True; sign-in accepted: new_sign_count=0
ES256 wrong origin refused: InvalidAuthenticationResponse
RS256 registration accepted: fmt=none, backed_up=False, device_type=CredentialDeviceType.SINGLE_DEVICE; our stored key equals the library's key: True; sign-in accepted: new_sign_count=4
RS256 wrong origin refused: InvalidAuthenticationResponse
```

The library accepted the registration and the sign-in of each key type.
The COSE key that our code stores is the same bytes as the key that the
library reads.

## GH53-AC4 and GH53-AC1: Chrome

A spike script started a small server with our check, and Chrome
158.0.8127.108 (headless, new profile) with a test extension. Chrome's
virtual authenticator (the `WebAuthn` commands of the DevTools protocol)
made the passkey. The relying party ID was `localhost`.

```text
PAGE register: {"ok":true,"alg":-7,"signCount":1,"be":false,"bs":false,"origin":"http://localhost:62518","attachment":"platform","transports":["internal"],"idLength":32}
PAGE sign-in:  {"ok":true,"signCount":2,"bs":false,"origin":"http://localhost:62518"}
PAGE sign-in again: {"ok":true,"signCount":3,"bs":false,"origin":"http://localhost:62518"}
redirect URL: https://anenaehaapmbnoejohdgcmfjihlbfjhf.chromiumapp.org/oauth
FLOW targets seen: [page http://localhost:62518/?flow=1&...]
FLOW result after 164 ms: https://anenaehaapmbnoejohdgcmfjihlbfjhf.chromiumapp.org/oauth?result={"ok":true,"signCount":4,"bs":false,"origin":"http://localhost:62518"}
FALLBACK options page with the site RP ID: {"ok":true,"signCount":4,"bs":false,"origin":"chrome-extension://anenaehaapmbnoejohdgcmfjihlbfjhf"}
```

What this shows:

- **A page.** Registration and two sign-ins passed our check. Chrome sent
  an ES256 key, attestation `none`, and a counter that grows.
- **The extension's sign-in window.** `launchWebAuthFlow` opens a normal
  page target. `navigator.credentials.get` works in it, with the origin of
  our host, and the redirect to `chromiumapp.org` returns to the
  extension.
- **The fallback.** An extension page with a host permission for the site
  can use the site's relying party ID. The origin is then
  `chrome-extension://<id>`. The build does not use this path.

### The real prompt

One more run used a visible Chrome with a new profile and no virtual
authenticator, on macOS 27. The owner used the prompts by hand. This was
not planned: the run was to end by a time limit.

- `PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()`
  returned `true`.
- On the page, `get()` stayed open for 107 seconds and then ended with
  `NotAllowedError`. So Chrome showed its dialog and waited.
- In the extension's sign-in window, `get()` returned a signed answer
  from a real authenticator. So the real prompt opens in that window. The
  spike server had no stored key for that passkey, so it did not check
  the answer.

## Not done

- **GH53-AC3, phones.** The `origin` and the key type that an iPhone and
  an Android phone send. This needs the owner's devices and the Apple
  team. It is now part of #22.
- **GH53-AC4, real devices.** A registration and a sign-in with iCloud
  Keychain, Google Password Manager, and a security key, each checked by
  our code. The owner does this on the deployed server (GH53-AC36).
- Chrome on Linux and on Windows.
