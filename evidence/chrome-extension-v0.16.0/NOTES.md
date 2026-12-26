## Evidence

This release gives the popup the destinations of the web app: Saved links,
Sessions, and Settings
([#134](https://github.com/NakamaDevs/atode/issues/134)). A local build has
its own name and icon
([#131](https://github.com/NakamaDevs/atode/issues/131)). The specs are
`docs/specs/gh-133-global-navigation.md` and
`docs/specs/gh-131-dev-extension-icon.md`.

This is a GitHub release only. It does not send the extension to the Chrome
Web Store. The owner starts that step.

The checks ran on `83efb5de` plus the version bump of this release.

| Check | Result | File |
|---|---|---|
| Unit tests of the extension | 213 passed | none |
| Local E2E in headless Chrome: the 19 test files of the extension, its sign-in, and its sync, with #101, #103, #109, #110, and #134 | 70 passed | `e2e-output.txt` |
| GH84-AC10 in that run: the exact Store ZIP in a clean profile | Passed | `e2e-output.txt` |
| `mise run extension:release` and `mise run extension:store-verify` on the Store ZIP | Passed | none |
| Both ZIPs have the name "Atode" and version 0.16.0. The permissions are the same as in 0.15.0 | Passed | none |
| The popup in both themes | Looked at | `popup-links-light.png`, `popup-sessions-dark.png` |

The two images show "Atode Dev", because the E2E loads the local build. The
data in them is synthetic.

### Not checked

- The full `mise run e2e`. The files that do not use the extension did not
  run for this release, except the web files in `evidence/web-v0.8.0/`.
- A real press of the toolbar button, the context menu, and the shortcuts on
  this build (#134).
- The local build next to the Store install (#131, AC8).
- The desktop acceptance (`mise run acceptance:desktop`). It opens a visible
  Chrome window.
- The production server.
