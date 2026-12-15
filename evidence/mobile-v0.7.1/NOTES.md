## Evidence

A tap on a saved link opens it in the default browser
([#85](https://github.com/NakamaDevs/atode/issues/85)). Before, a tap did
nothing.

- The whole saved-link row takes the tap. On iOS the app calls
  `UIApplication.open`, so the link opens in the default browser that the
  person set in Settings: Safari, unless they chose another.
- The app opens only `http` and `https` URLs with a host. When a link does
  not open, the toast "Could not open the link" shows.
- A long press, a scroll, and a pull to sync do not open the link.

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` with version 0.7.1, with the 15 tests of `test/open_link_test.dart` (mock launcher: valid URL, URL not valid or not supported, launch failure, launcher error, tap surfaces, screen reader, long press) | 97 passed, 8 skipped | `mobile-check-output.txt` |
| `mise run mobile:e2e:ios` on the simulator (iPhone 18 Pro, iOS 27.2) at `8803a2f3` with the E2E store reader fix: Maestro taps a synthetic saved link; Safari loads the page again and shows its body | passed | `mobile-ios-e2e-output.txt`, `ios-9-link-opened-in-safari.png` |
| `mise run mobile:package`: the Android release APK builds with the Kotlin `openExternal` | passed | not kept |

Full notes, with the failed runs and their causes:
`evidence/mobile-gh85-open-links-2026-12-15/NOTES.md`.

Not verified before this release: a real iPhone, a default browser other
than Safari, and Android on a device. The owner checks the TestFlight build
on the phone.
