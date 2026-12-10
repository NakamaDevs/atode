## Evidence

This release fixes #47 in the web app. A revoked device read "Added
2026-12-09 · last used neverrevoked", because the page joined the dates and
the state with no space. The row now reads "last used never · revoked".

The web app ships inside the server image. This fix reaches production
with the next server deploy. No deploy was made for this release.

| Check | Result | File |
|---|---|---|
| Local E2E (`mise run e2e`, commit `69df01b` plus a changelog line) with the stub GitHub. M10-AC18 checks that the revoked row ends with "last used <date> · revoked" (GH47). | passed (54 passed in all) | `e2e-output.txt` |
| The screenshot gallery (`mise run screenshots`, at `002ce47`): the device list with a revoked device, on synthetic data | the row reads "last used never · revoked" | `web-signed-in-light.png` |

The screenshot holds synthetic data only: the account `demo`, links on
`example.com`, `example.org`, and `example.net`, and a local server with a
new database.

Not verified: the deployed web app. It still shows the old text until the
next server deploy.

Files:

- `e2e-output.txt`
- `web-signed-in-light.png`

No file holds a token or an IP address.
