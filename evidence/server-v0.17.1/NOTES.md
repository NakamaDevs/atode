## Evidence

Production runs this version since December 28, 2026. The deployed build is
`0.17.1-08ecabde9eab`, GitHub deployment 8915788733. The tag is on a later commit, which adds this
evidence.

This version updates the privacy policy at `/privacy`, with the effective date
December 28, 2026 ([#132](https://github.com/NakamaDevs/atode/issues/132)).
The self-hosting files allow "Sign in" of the Chrome Web Store version of the
extension ([#168](https://github.com/NakamaDevs/atode/issues/168)). There is no
migration.

| Check | Result | File |
|---|---|---|
| `mise run deploy` | Passed | `deploy-output.txt` |
| `mise run smoke` | Passed | `smoke-output.txt` |
| `mise run schema:deployed` | Passed | `schema-deployed-output.txt` |
| `mise run e2e:deployed` | Passed | `e2e-deployed-output.txt` |
| `/privacy` on production shows the new date | Passed | none |
| `mise run e2e:selfhost`, with GH168-AC1 to AC3, at `a0148494` | Passed | `gh113-selfhost-e2e-output.txt` |
| `mise run verify` at `08ecabde` | Passed (pre-push hook) | none |

### Known limits

- Chrome gives the Store ID only to the item from the Store. So the
  self-hosting E2E uses that ID in the sign-in requests, and it does not load
  the Store build itself.
- The self-hosting files use the image of server 0.16.1, so `e2e:selfhost`
  tests that image and not 0.17.1.
- The owner of an existing self-hosted server must download the new
  `compose.yaml` and start again.

### Not checked

- The web app in a real browser with the owner's account.
- "Sign in" of the installed Chrome Web Store version on a self-hosted server.
