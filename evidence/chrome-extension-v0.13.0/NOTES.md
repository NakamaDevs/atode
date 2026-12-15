## Evidence

The extension keeps no link library
([#77](https://github.com/NakamaDevs/atode/issues/77), spec
`docs/specs/gh-77-scale.md`, Part 4). It reads from the server, as the web
app does.

- The popup reads the newest links from the server, 50 at a time, with a
  "More" button, and has a search field. The server calls are
  `link.recent` and `link.search`.
- A save goes to the server at once. With no connection, with no server,
  or with a full account, it waits in the browser and goes later.
- The browser keeps the settings, the saves that wait, and the last 50
  links that the popup showed.
- The first start after the update removes the links that version 0.12.0
  or older kept. Changes that the old sync did not send go to the server
  first.
- The manifest does not ask for `unlimitedStorage`.

It needs a server with the two calls. Production has them since release
`0.14.0-437bfaef4c3b`.

| Check | Result | File |
|---|---|---|
| The unit tests of the link service, the outbox, the cache, the removal of the old library, the worker, and the popup | 104 passed, in `mise run verify` on `437bfaef` | none |
| Local E2E (`mise run e2e`) on `437bfaef` | 72 passed, 2 skipped | `e2e-output.txt` |
| GH77-AC45 in that run, a real Chrome and a local server with 150,000 links: the popup opens | 0.33 s | `e2e-output.txt` |
| "More", the next 50 links | 0.45 s | `e2e-output.txt` |
| Search with one match; search with no match | 0.42 s; 0.41 s | `e2e-output.txt` |
| One save | 0.18 s | `e2e-output.txt` |
| `chrome.storage.local` after these steps | 25,299 bytes (0.12.0: 172,434,506 bytes) | `e2e-output.txt` |
| The extension made no `link.list` and no `link.changes` call in that scenario | passed | `e2e-output.txt` |
| GH77-AC42 in that run: the update removes the old library and sends the change that waited | passed | `e2e-output.txt` |
| Deployed E2E (`mise run e2e:deployed`) with the 0.13.0 build, against server release `0.14.0-437bfaef4c3b` | 21 passed, 23 skipped | `e2e-deployed-output.txt` |
| The Chrome Web Store check of the 0.13.0 build (`mise run extension:store-zip`) | passed | none |

The times have no network: Chrome and the server ran on one computer.

An earlier full local run, on a commit before `437bfaef`, failed the two
GH-77 scenarios. The test wrote the old library before the worker ended
its first start, so the worker did not remove it. The test now waits for
that start. The extension code did not change for this.

What changes for the person:

- "Mark read", "Mark unread", and "Archive" need a connection. A link
  that waits has only "Open".
- With no server set, the popup shows only the saves that wait.

Not checked:

- The update in a real Chrome profile with a large 0.12.0 library. The
  test removed 2 links.
- The two server calls on production with a large account. The
  production account has 22 links before the import.
- The extension against a server with `ATODE_MIN_CLIENT_VERSIONS` set.
  Production has no such setting yet.
