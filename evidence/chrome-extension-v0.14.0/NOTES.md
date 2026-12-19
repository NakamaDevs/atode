## Evidence

"Save all tabs" saves each web tab of the window as one session
([#109](https://github.com/NakamaDevs/atode/issues/109), spec
`docs/specs/gh-109-tab-sessions.md`).

- A session is a tag, `session:` and a name. With no name, it is the local
  date and time.
- After the save, the session opens in the web app and the saved tabs close.
  Pinned tabs, and tabs that were not saved, stay open. Options keep all
  tabs open, or close the pinned tabs too.
- "Sessions" in the popup lists the sessions and opens one in a new window.
- An option makes a click on the button save all tabs. The menu of the
  button and two shortcuts save one tab or all tabs.
- `tabs` replaces `activeTab` in the permissions. Chrome describes it as
  "Read your browsing history".
- The options page puts the API token last
  ([#110](https://github.com/NakamaDevs/atode/issues/110)). Version 0.13.1
  had this change, but its release did not finish.

It works with the server in production. It does not need new server code.

| Check | Result | File |
|---|---|---|
| Unit tests of the extension | 154 passed | none |
| Local E2E (`mise run e2e`) on `90ebd398`, the 0.14.0 build, headless Chrome | 97 passed, 3 skipped | `e2e-output.txt` |
| GH109-AC1 to AC4, AC6, AC7, AC9, AC10, and AC12 to AC18 in that run | passed | `e2e-output.txt` |
| The Chrome Web Store check of the build (`mise run extension:release`) | passed | none |

An earlier full run, on `837164ee`, failed one check: GH99-AC16, a web
search of 150,000 links, took 8.0 s. The limit is 3 s. `mise run verify` ran
at the same time. Alone, the search took 0.98 s. No limit changed.

Known limits:

- Until the next server deploy, "Open Atode" shows the list of links, and
  "Open session" shows that list with the filter of the session. The
  Sessions page of the web app comes later.
- The web app has its own sign-in. A person who is signed in only in the
  extension sees the sign-in page after a save.
- With OneTab installed, only one of the two extensions gets `Alt+Shift+1`.

Not checked:

- A real press of the button, its menu, and the shortcuts. The E2E sends
  the events to the built worker.
- The desktop acceptance (`mise run acceptance:desktop`). It opens a visible
  Chrome window.
- The deployed E2E. It restarts the production server, and a data import
  runs there.
