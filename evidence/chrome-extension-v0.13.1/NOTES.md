## Evidence

The options page puts the API token last
([#110](https://github.com/NakamaDevs/atode/issues/110), spec
`docs/specs/gh-110-handoff-sign-up.md`).

- "Sign in" is the first action. The token form is in a closed section, "Use
  an API token instead", below it.
- The page no longer says that links stay in the browser without a server.

It works with the server in production. It does not need new server code.

| Check | Result | File |
|---|---|---|
| Unit tests of the extension | 108 passed | none |
| Local E2E (`mise run e2e`) on `7346e2a4`, the 0.13.1 build, headless Chrome | 91 passed, 3 skipped | `e2e-output.txt` |
| GH110-AC8 in that run: the token section is closed, and stays open after a refused token | passed | `gh110-options.png` |
| GH53-AC34 in that run: sign-in with a passkey and with GitHub, and sign-out | passed | `e2e-output.txt` |

The E2E ran before the rebase onto `99105a73`, which changes no extension
file. On `main` the bump commit has another SHA than `7346e2a4`.

Known limit: the sign-in window takes an invite only after the next server
deploy. Until then, a new person opens the invite link in a browser tab
first. The E2E used a local server that has the new window.

Not checked:

- The desktop acceptance (`mise run acceptance:desktop`). It opens a visible
  Chrome window.
- The deployed E2E. A data import runs on production.
- A real authenticator.
