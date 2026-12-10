## Evidence

This is the first release of the Atode Alfred workflow
([#28](https://github.com/NakamaDevs/atode/issues/28), spec
`docs/specs/gh-28-alfred-workflow.md`, guide `docs/alfred.md`). It needs
the `atode` CLI, 0.4.0 or later.

No agent ran the workflow in Alfred. The tests run the script of the
workflow, and they read `info.plist` as a file. The first import into
Alfred is an owner step.

| Criteria | Proof | Result |
|---|---|---|
| GH28-AC1: the build | `script-test-output.txt` | Pass |
| GH28-AC2, AC3, AC6, AC8, AC9, AC12: `atode.sh` with a fake CLI and a fake dialog | `script-test-output.txt` | Pass, 44 tests |
| GH28-AC3, AC4, AC6, AC8: the `atode alfred` commands | Unit tests in `packages/atode_cli` (in `cli-v0.4.0`) | Pass, 24 tests |
| GH28-AC5, AC10, AC12: the built workflow file with the compiled binary and a local server | `e2e-output.txt` | Pass, 8 of 8 |
| GH28-AC7: the frontmost tab of a real browser | Owner step | Not done |
| GH28-AC11: import into Alfred, sign-in, save, and search on production | Owner step | Not done |

Files:

- `e2e-output.txt`: the test builds the workflow file, unpacks it, and
  runs its `atode.sh` as Alfred does. A wrong token is refused. A save
  with a URL and a save of the frontmost tab reach the server. A link of
  another client shows in the search after the background sync. "Read" and
  "archive" reach the server. With 10,003 links, the median search time is
  136 ms. No output and no file holds the token.
- `script-test-output.txt`: the build, `info.plist`, and each action of
  `atode.sh`. The pasted token reaches the CLI on standard input only.
  The script tests also pass in a Debian container, where `/bin/sh` is
  dash. The first release run found that the background sync held the
  output open under dash; the test now runs under each shell.

Known limits:

- Sign-in is a pasted token. GitHub sign-in waits for #27.
- The workflow holds no `atode` binary. The person installs the CLI, and
  a CLI release has no macOS binary yet (#50).
- No Firefox tab.

Not checked:

- Alfred did not load this `info.plist`. Its keys come from the builder's
  knowledge of the Alfred 5 format. A wrong key can stop the import, the
  two keywords that use `{var:...}`, or Cmd+Enter and Alt+Enter.
- Alfred 6.
- `front_tab.js` with a real browser, and the macOS permission prompt. The
  script compiles; nothing ran it.
- The sign-in dialog and the notifications on a real screen.
- If the owner's Alfred has the Powerpack. A workflow needs it.
