## Evidence

This release leaves the GoodLinks data out of the phone store
([#77](https://github.com/NakamaDevs/atode/issues/77)). The import of #41
puts the GoodLinks data of each link in the `goodlinks` namespace of
`customAttributes`. No screen of the app shows it. The app now asks the
server to leave that namespace out of each sync page (`omit` on
`link.changes`), and it removes the namespace from each answer of the
server. In the measurement with 150,000 synthetic links the store was
205 MB with the data and 46 MB without it. The server keeps the data: a
state with a smaller map and the same attributes clock removes nothing.
The spec is `docs/specs/gh-77-scale.md`, Part 6 (GH77-AC59 to AC63).

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` with `lib/src/version.dart` at `0.7.4` (GH77-AC62 is in `test/server_connection_test.dart`) | 114 passed, 8 skipped | `mobile-check-output.txt` |
| The sync backend sends the list and removes the namespaces (GH77-AC61), and the merge keeps the data of the server (GH77-AC63) | 30 and 16 passed | `client-omit-test-output.txt` |
| The server leaves the namespaces out, refuses a list that is not valid, and keeps the data when the smaller state comes back (GH77-AC59, AC60), on a local Postgres | 11 passed | `server-omit-test-output.txt` |

`mise run verify` passed on the commit before the version change.

Known limits:

- **The production server does not have `omit` yet.** A server deploy
  waits until the #41 import ends. Until then the server sends full
  pages, and the app removes the data when a page comes. The store is
  small at once; the download gets small after the deploy. Serverpod
  ignores a parameter that a method does not declare, so the call works
  on the older server. This was read in the Serverpod 4.2.0 code, not
  tested against the production server.
- A link that the app already has keeps its GoodLinks data until the
  server sends the link again.
- Nothing loads GoodLinks data on demand. No screen shows it.
- The 46 MB and 205 MB come from the store measurement on a MacBook with
  synthetic data, not from a phone.
- The server tests could not compile before the server code, so they did
  not run red first. The test of GH77-AC63 passed at once: it guards a
  rule that the merge already had.

### Not checked

- A first sync of a large library on a real iPhone. The owner's phone is
  measured during and after the import.
- Android (after #67).
