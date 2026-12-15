## Evidence

The extension keeps and syncs a library of 150,000 links
([#76](https://github.com/NakamaDevs/atode/issues/76),
[#77](https://github.com/NakamaDevs/atode/issues/77); specs
`docs/specs/gh-76-extension-storage.md` and
`docs/specs/gh-77-scale.md`).

- It keeps each link under its own key of `chrome.storage.local` and asks
  for `unlimitedStorage`. The first start after the update moves the links
  of the old single value.
- A sync applies each page of 500 links when it comes and saves its place.
- It sends its build, `chrome-extension/0.12.0`, with each sync pull and
  with the server check. A server with a minimum client version refuses a
  pull with no build.

| Check | Result | File |
|---|---|---|
| The unit tests of the keyed store, the page writes, and the build (`keyed_link_store_test`, `link_syncer_test`, `server_check_test`) | passed in `mise run verify` | not kept |
| Local E2E (`mise run e2e`) on `70c01c9a` | 72 passed, 2 skipped, 1 failed | `e2e-output.txt` |
| GH76-AC7 in that run: first sync of 150,000 links with GoodLinks attributes | 5 min 42 s; 172,434,506 bytes in `chrome.storage.local`; one save after it 52 ms | `e2e-output.txt` |
| GH76-AC1 in that run: Chrome gives the same install warnings with `unlimitedStorage` as without it | passed | `e2e-output.txt` |
| GH76-AC8 in that run: the links of the old single value stay after the update | passed | `e2e-output.txt` |
| Deployed E2E (`mise run e2e:deployed`) with the 0.12.0 build, against server image `0.13.0-ab35d22f9f88` | 21 passed, 24 skipped | `e2e-deployed-output.txt` |

**The one failed test is not of the extension.** `GH39-AC33` (Ctrl-C stops
the GoodLinks import of the CLI) fails on `main` without this change. It
is [#80](https://github.com/NakamaDevs/atode/issues/80).

The first local E2E run of this change failed 10 extension scenarios,
because they read the old single storage value and the old permission
list. The scenarios now read each link by its own key.

The local E2E ran before the version changed from 0.11.0 to 0.12.0. The
deployed E2E ran with 0.12.0.

Not checked:

- The update in a real Chrome profile with a large library. The test
  moved 3 links of the old value.
- The extension against a server with `ATODE_MIN_CLIENT_VERSIONS` set.
  Production has no such setting yet.
- A first sync of the real account. It has 20 links before the import.
