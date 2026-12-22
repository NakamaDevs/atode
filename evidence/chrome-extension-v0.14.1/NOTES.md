## Evidence

The Chrome Web Store rejected 0.14.0 (item `demonegdocanclehldpdkjjfacaddibe`)
on 2026-12-22. It said that the item asks for `storage`, `alarms`, and `tabs`
but does not use them
([#123](https://github.com/NakamaDevs/atode/issues/123), spec
`docs/specs/gh-123-static-permission-use.md`).

The extension uses each of them. The 0.14.0 code reached the Chrome functions
by name at run time, so the built JavaScript did not contain
`chrome.storage`, `chrome.alarms`, or `chrome.tabs`. Version 0.14.1 calls
each function directly, for example `chrome.storage.local.get`,
`chrome.alarms.create`, and `chrome.tabs.query`. The permissions and the
behavior do not change.

| Check | Result | File |
|---|---|---|
| Unit tests of the extension | 170 passed | none |
| Tests of the build scripts, with the new permission check (GH123-AC2) | 50 passed | none |
| The build of 0.14.1: each permission has a direct `chrome.<api>` call | passed | `e2e-output.txt` (the build lines) |
| Local E2E (`mise run e2e`) on `f2538156`, the 0.14.1 build, headless Chrome | 104 passed, 3 skipped | `e2e-output.txt` |
| GH84-AC10 in that run: the Store ZIP loads, with no key | passed | `e2e-output.txt` |

Known limits:

- Only a new review of the Chrome Web Store can show that it accepts the
  direct calls.
- The check needs one direct call for each permission. It does not check
  every call.

Not checked:

- The desktop acceptance.
- A real press of the button, its menu, and the shortcuts. The E2E sends
  the events to the built worker.
