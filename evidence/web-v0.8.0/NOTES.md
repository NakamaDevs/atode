## Evidence

This release makes Saved links the home of the web app, with one navigation
for Saved links, Sessions, and Settings
([#133](https://github.com/NakamaDevs/atode/issues/133)). It is the first
release with the offline demo
([#147](https://github.com/NakamaDevs/atode/issues/147)). The specs are
`docs/specs/gh-133-global-navigation.md` and `docs/specs/gh-147-web-demo.md`.

**This release does not change production.** The web app ships in the server
image, and the server deploy is on hold.

The checks ran on `fcca74b2` plus the version bump of this release.

| Check | Result | File |
|---|---|---|
| Unit tests of the web app | 211 passed | none |
| Local E2E in Chrome: #133, #147, #109, #105, #108, #99, and the web app | 26 passed, 1 failed (GH147-AC1a, see below) | `e2e-output.txt` |
| E2E of the demo again, alone | 9 passed | `demo-e2e-output.txt` |
| `mise run web:demo` makes `atode-web-demo-0.8.0.zip` with 9 files, and `shasum -c SHA256SUMS` accepts it | Passed | none |

The release workflow builds the ZIP again. Use the `SHA256SUMS` file of the
release, not the sum in `demo-e2e-output.txt`.

### The failed demo test

GH147-AC1a failed in 2 of 6 runs of the demo tests. The test types in the
search field immediately after a click on "Saved links". The app moves the
focus to the page heading one frame after the click, so the heading can get
the keys. A temporary probe measured this: 37 of 40 tries lost keys or the
focus. With a wait for the focus of the heading, 0 of 40 did. The fault is in
the test. This release does not change the test.

### Not checked

- The full `mise run e2e`.
- The web app in production, or with a real GitHub account or passkey.
- The demo on the Genkan site.
- The owner's check in a real browser (#133).
