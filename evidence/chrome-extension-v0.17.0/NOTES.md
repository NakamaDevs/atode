## Evidence

The options page now names the data that goes to the server, above "Sign in".
A new sign-in or token needs an `https` server, except on the same computer
([#132](https://github.com/NakamaDevs/atode/issues/132)). The spec is
`docs/specs/gh-132-store-trust.md`. The permissions are the same as in 0.16.0.

This is a GitHub release only. It does not send the extension to the Chrome
Web Store. The owner starts that step.

The E2E ran at `d06187a1`. The next commits, `a0148494` and
`08ecabde`, change no code of the extension or of the server program, so the
result stays valid.

| Check | Result | File |
|---|---|---|
| Unit tests of the extension, with GH132-AC1 to AC3 and AC5 | 229 passed | none |
| `mise run e2e`: headless Chrome 159 and a local server | 132 passed, 3 skipped, 0 failed | `e2e-output.txt` |
| GH84-AC10 to AC12 in that run: the exact Store ZIP in a clean profile | Passed | `e2e-output.txt`, `gh84-store-zip.txt` |
| `mise run extension:release` and `mise run extension:store-verify` at `a0148494` | Passed. The Store ZIP is the same file as in the E2E | none |
| `mise run verify` at `08ecabde` | Passed (pre-push hook) | none |
| `mise run e2e:deployed` at `08ecabde`: this extension with production server 0.17.1 | Passed | in `server-v0.17.1` |
| The options page in both themes | Looked at | `options-light.png`, `options-token-dark.png` |

The 3 skipped tests are the desktop scale test and the desktop E2E, which have
their own tasks, and one test that needs the deployed server.

The two images show "Atode settings Dev", because that test loads the local
build. The release build has no "Dev".

### Known limits

- The exit code of the `mise run e2e` task was not seen. The shell that
  started it was paused during the run, so that no other heavy task started
  after it. The result comes from the test output: "All tests passed!".
- The run took 21 min 43 s, because the Mac had a high load. No test had a
  time-out.
- A browser that is signed in to an `http` server stays signed in.
- These changes do not promise that a warning of Chrome or of the Chrome Web
  Store goes away.

### Not checked

- The desktop acceptance (`mise run acceptance:desktop`). It opens a visible
  Chrome window.
- A real press of the toolbar button, the context menu, and the shortcuts on
  this build.
- An update from the Store version 0.16.0 in a real browser profile.
