## Evidence

This release moves the screens of the desktop app from Material to shad,
with the Atode theme (#60): zinc with a cyan accent, the luma style, and
the Inter font. The app does the same things as 0.1.0. It shows the light
or the dark theme as the system setting says.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| Theme package and desktop checks (`mise run desktop:check`, Flutter 3.50.2): analysis, format, 6 theme tests, and 35 desktop tests. The 30 tests of 0.1.0 pass with new keys for the icon buttons. | passed | `desktop-check-output.txt` |
| The two themes: the light theme is equal to the theme in #60, and the dark theme has zinc dark, the cyan dark accent, and the same radius, style, and font (GH60-AC2, AC3). | passed | `desktop-check-output.txt` |
| Inter comes from the app. Each bundled file has the SHA-256 that `google_fonts` 9.0.0 names. Each text on the screens is in Inter, and `google_fonts` reports no font that it could not load (GH60-AC4). | passed | `desktop-check-output.txt` |
| No font request: runtime fetching is off, the test makes no HTTP client, and the HTTP client of `google_fonts` refuses a request (GH60-AC5). | passed | `desktop-check-output.txt` |
| The license of Inter (OFL 1.1) is an asset and a license entry. The local macOS build stops if the bundle does not hold `OFL.txt` and the six Inter files (GH60-AC6). | passed | `desktop-check-output.txt`; build script |
| The app follows the system brightness, its root is `ShadApp`, and no file of `lib` imports a Material library (GH60-AC7, AC8). | passed | `desktop-check-output.txt` |
| Local desktop E2E (`mise run desktop:e2e`, commit `95703db`, macOS 27.2.1 arm64) against a local server with a new database. The app signs in with a token, saves three synthetic links, marks one read, archives one, syncs, turns the MCP switch off, and signs out. The bundled `atode mcp serve` stops with `mcp_off`, and with the switch on it finds a link of the app (GH30-AC14, AC15). | passed (3 of 3) | `desktop-e2e-output.txt` |
| Screenshots of the real app in the E2E run (dark system setting) | sign-in, unsynced links, search and details, unread list, settings | `desktop-*.png` |
| The same six screens before (Material, commit `2a588ab`) and after (shad), light and dark, on synthetic links | 12 before, 12 after | `before-*.png`, `after-*.png` |

The before and after files come from a widget test
(`apps/desktop/test/screenshots_test.dart`), not from a window. That test
loads a fixed-width system font for the set-up line. The real app on macOS
shows that line in the text font, as 0.1.0 did. See `desktop-settings.png`.
In the two `after-desktop-save-*.png` files, the tooltip of the button shows
behind the dialog, because the test pointer stays on the button.

Every file holds synthetic data only: links on `atode.example` and
`atode-e2e.example`, a local server on `localhost`, and profile names of the
run. The app and the binary kept their tokens in the login Keychain, and
both signed out at the end. No Keychain entry of the run was left.

Changed for the person who uses the app:

- A right-click on the title, the URL, or the set-up line shows no "Copy"
  menu now. Select the text with the mouse, and copy with the keyboard.

Dependencies: `shad` is the NakamaDevs fork of `serverpod/shad` at commit
`f122003f3a4a4056f5cda2141f2eafbeb932c5b0`, which is version 1.0.2 (MIT).
`google_fonts` is 9.0.0. It brings `path_provider`, the first plugin of the
app.

Not verified:

- The Linux build with the new packages on a local computer. The release job
  builds it, runs the widget tests, and runs the self-check.
- The macOS app on a computer other than the build computer.
- Browser sign-in against `https://atode.nakamadevs.com/` from this build.
  The E2E uses a token.
- A screen reader on the new screens. A test checks the label and the tap
  action of each icon button only.

Files:

- `desktop-check-output.txt`, `desktop-e2e-output.txt`
- `desktop-sign-in.png`, `desktop-not-synced.png`,
  `desktop-search-details.png`, `desktop-unread.png`, `desktop-settings.png`
- `before-desktop-<screen>-<light|dark>.png` and
  `after-desktop-<screen>-<light|dark>.png` for the screens `sign-in`,
  `not-synced`, `search-details`, `unread`, `save`, and `settings`

No file holds a token or an IP address.
