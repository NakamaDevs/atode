# GH-110 sign-up from the sign-in window, local, 2026-12-19

Spec: `docs/specs/gh-110-handoff-sign-up.md`. The commit of the run is in
the header of `e2e-output.txt`. All people, invites, and GitHub accounts are
synthetic.

| Check | Result |
|---|---|
| Full local E2E (`mise run e2e`), headless Chrome 159 and a local server | 91 passed, 3 skipped |
| GH110-AC9: invite link, passkey, recovery code, Allow, a saved page on the server, sign-out, sign-in with the passkey | passed |
| GH110-AC10: an invite link of another origin sends nothing | passed |
| GH110-AC6: a listed GitHub ID gets an account, another ID gets "Not invited" and no account | passed |
| GH110-AC8: the token section is closed, and stays open after a refused token | passed |
| GH110-AC1 to AC5, and AC7: server tests | passed |

Before the change, 10 of the 13 new server tests failed. The other 3 check
rules that already held: the two of GH110-AC4, and Deny of GH110-AC3.

The recovery code in `gh110-window-recovery.png` is a placeholder.

Not verified:

- The deployed server. The server code waits for a deploy.
- A real authenticator. The run uses the virtual authenticator of Chrome.
- The sign-up from the command line, Alfred, the desktop app, and the local
  MCP server in a browser. They open the same page. The E2E signs up from
  the extension only.
- The screenshot gallery in `docs/screenshots/` still shows the old options
  page.
