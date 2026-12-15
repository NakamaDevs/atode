## Evidence

This release adds "Sign in with GitHub" on iOS 17.4 or later
([#22](https://github.com/NakamaDevs/atode/issues/22)). The app opens the
GitHub hand-off of the client `atode-ios` in `ASWebAuthenticationSession`
with the `https` callback `/app/oauth/ios`. It checks the `state`, the
`iss`, and the address of the redirect, and trades the code with its PKCE
verifier. The device session stays in the Keychain.

The server side runs in production since `0.14.0-437bfaef4c3b`, which
holds `e04e1932`.

| Check | Result | File |
|---|---|---|
| Server and app tests written first, before the code | failed first, as expected | `tests-fail-first.txt` |
| `mise run mobile:check` after the bump, with `lib/src/version.dart` at `0.7.2` | 111 passed, 8 skipped | `mobile-check-output.txt` |
| `mise run release:check` stops a version file that differs (REL-AC23), shown with `version.dart` set back to `0.7.1` | stopped, as expected | `release-check-version-mismatch-output.txt` |
| The GitHub sign-in tests (GH22-AC11, AC14, AC15, AC19) | 14 passed | `github-sign-in-tests-output.txt` |
| `flutter build ios --simulator --debug --no-codesign`: the Swift code of `ASWebAuthenticationSession` compiles | built | `simulator-build-output.txt` |
| Production: the release holds `e04e1932`, the Apple file has `applinks` for `/app/oauth/ios` only, the redirect page shows no code or state with `no-store` and `no-referrer`, and authorize takes the `atode-ios` redirect and refuses another | passed | `production-checks.txt` |

### The first run

The first run, [49533976099](https://github.com/NakamaDevs/atode/actions/runs/49533976099),
failed in the app tests: 110 passed, 1 failed. The bump changed
`pubspec.yaml`, but `lib/src/version.dart` still said `0.7.1`, so GH77-AC27
failed. Nothing was uploaded or published. The fix sets the constant to
`0.7.2`. `release:check` now compares the version files of each component,
so the pre-push verify stops such a bump (REL-AC23).

### Not checked

- The `https` callback on a real iPhone (GH22-AC2, iOS part). The owner
  tests it with this TestFlight build.
- The callback on the simulator. The app associates only with
  `atode.nakamadevs.com`, so the simulator cannot give a redirect of the
  local stack (`localhost`) to the app.
- The end-to-end run of GH22-AC16 and Android (after #67).
