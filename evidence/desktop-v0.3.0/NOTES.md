## Evidence

This release changes the app ID of the desktop app to
`com.nakamadevs.atode.desktop` on macOS and Linux (#59), the owner's choice
of 2026-12-14. 0.2.0 used `dev.nakamadevs.atode.desktop`. The screens and
the functions are the same as in 0.2.0.

**If you update from 0.2.0:** quit Atode and replace the app. Your links and
your sign-in stay. The app has no Developer ID signature, so macOS can ask
for your login password once for each Keychain item that the new build
reads: Atode asks for the `desktop` item, and the bundled `atode` (the MCP
server) can ask for the `mcp` item. Enter the password and choose **Always
Allow**. If you choose **Deny**, or the app shows the sign-in screen, sign
in once. There is no old item to remove.

Why the sign-in stays: the app keeps it in the login Keychain item with
the service `dev.nakamadevs.atode` and the account `desktop`, and the links
in `~/Library/Application Support/atode/desktop`. Neither comes from the
app ID. The issue expected a lost sign-in; the spec
(`docs/specs/gh-59-desktop-app-id.md`) records why that does not happen.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: the app ID in the macOS config, the test target and the Linux config, and no old ID in `macos`, `linux` or `lib` (GH59-AC1, AC2); analysis, format, 6 theme tests and 36 desktop tests, with the Keychain service test (GH59-AC3) | passed | `desktop-check-output.txt` |
| The Linux package: the `.desktop` entry has `StartupWMClass=com.nakamadevs.atode.desktop` (GH59-AC2), and the 0.2.0 package checks pass | passed (6 of 6) | `desktop-package-test-output.txt` |
| Local desktop E2E (`mise run desktop:e2e`, commit `8fdd68b`, macOS 27.2.1 arm64) against a local server with a new database: the built app has `CFBundleIdentifier` `com.nakamadevs.atode.desktop`; it signs in with a token, saves three synthetic links, marks one read, archives one, syncs, turns the MCP switch off, and signs out; the bundled `atode mcp serve` stops with `mcp_off`, and with the switch on it finds a link of the app (GH59-AC4, GH30-AC14, AC15) | passed (3 of 3) | `desktop-e2e-output.txt` |
| Screenshots of the real app in the E2E run | sign-in, unsynced links, search and details, unread list, settings | `desktop-*.png` |

The ID check was written before the change, and it failed then with "apps/desktop/macos/Runner/Configs/AppInfo.xcconfig must set
the app ID com.nakamadevs.atode.desktop."

Every file holds synthetic data only: links on `atode-e2e.example` and a
local server.

Not verified:

- The update of a real 0.2.0 install with a signed-in profile. A test of
  that would show the Keychain password prompt on the owner's screen. The
  owner's own update is that check.
- The Linux build in a real GNOME or KDE session. The window class match
  is checked only in the package.
- A run of 0.2.0 and 0.3.0 at the same time on one profile.
