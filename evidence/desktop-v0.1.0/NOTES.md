## Evidence

This is the first release of the Atode desktop app (#30), for macOS on
Apple Silicon and for Linux x64.

The macOS build is **not signed with a Developer ID and not notarized**.
The release job on the GitHub macOS runner builds it, with an ad hoc
signature. Gatekeeper blocks it on first start. `docs/desktop.md` tells you
how to open it, and gives the owner steps to sign and notarize a later
build. The Linux `.deb` and tarball come from the release job on Ubuntu.

| Check | Result | File |
|---|---|---|
| Local desktop E2E (`mise run desktop:e2e`, commit `b6e6c72`, macOS 27.0.1 arm64, Flutter 3.50.2) against a local server with a new database. The app signs in with a token, saves three synthetic links, marks one read, archives one, syncs, turns the MCP switch off, and signs out. The server then has the three links with the right read and archived states. | passed (3 of 3) | `desktop-e2e-output.txt` |
| The bundled `atode` binary of the release build, with the MCP switch off: `atode mcp serve` stops with `mcp_off` (GH30-AC14). | passed | `desktop-e2e-output.txt` |
| The same binary with the switch on: the MCP tool `search_links` finds a link that the app saved (GH30-AC15). | passed | `desktop-e2e-output.txt` |
| Widget tests (`flutter test` in `apps/desktop`): sync timers, sign-in, the list, details, save, settings, and errors. | 30 passed | release job log |
| The release job on Linux: the widget tests, `flutter build linux`, the `.deb` and tarball, and `atode-desktop --self-check` under `xvfb-run`. | see the release job | release job log |
| Screenshots of the app in the E2E run, on synthetic data | sign-in, unsynced link, search and details, unread list, settings | `desktop-*.png` |

The screenshots and the output hold synthetic data only: links on
`atode-e2e.example`, a local server on `localhost`, and profile names of the
run. The app and the binary kept their tokens in the login Keychain, and
both signed out at the end. No Keychain entry of the run was left.

Not verified:

- The macOS app on a computer other than the build computer.
- Browser sign-in against `https://atode.nakamadevs.com/` from the app. The
  E2E uses a token; the browser hand-off code is the code of `atode login`
  (#53), with the client `atode-desktop`.
- A full Linux E2E. The Linux build runs the widget tests and the
  self-check only.

Files:

- `desktop-e2e-output.txt`
- `desktop-sign-in.png`, `desktop-not-synced.png`,
  `desktop-search-details.png`, `desktop-unread.png`,
  `desktop-settings.png`

No file holds a token or an IP address.
