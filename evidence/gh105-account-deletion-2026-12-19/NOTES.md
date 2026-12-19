# Account backup and deletion (#105, #106)

Local runs on 2026-12-19, on an Apple Silicon Mac. All accounts and links
are synthetic. No run touched a deployed server.

| Check | Result |
|---|---|
| `dart test scenarios/gh105_account_deletion_test.dart` in Chrome, local server and stub GitHub | 3 passed. A person with GitHub signs in, comes back to the page, downloads and unpacks a backup, signs in again after 11 minutes, and deletes. A person with a passkey does the same. Another return address goes to `/`. See `e2e-output.txt`. |
| Server integration: `account_delete_test.dart`, `account_export_test.dart`, `github_sign_in_test.dart` | 15, 8, and 30 passed |
| The same tests with a guard removed | They fail. Removed guards: the fresh sign-in, the account check under the write lock, the retry after a deadlock, the block of exports, and the snapshot. |
| All 30 files of `e2e/scenarios`, each in its own process, after the rebase on `18c4aae2` | No failure. The two desktop files (`gh30_desktop_test.dart`, `gh77_desktop_scale_test.dart`) skip their tests in this run. |
| `mise run verify` after the rebase | Passed |

## The write race

Five rounds of six writers (save, update, article, report) ran against one
deletion each. Each writer stopped with 401, and no row stayed. The first
run found a deadlock: a backup report and the deletion locked two tables in
opposite orders, and one writer got 500. The report now locks the account
first. The deletion also runs again when the database stops it for a
deadlock.

## GH106-AC8: a large account

`cd e2e && dart test acceptance/gh106_export_scale_test.dart`

| Measure | 150,000 links | 150,000 links and 20,000 articles of 5 kB |
|---|---|---|
| Time of the export | 32.7 s | 77.3 s |
| Time of the download | 0.1 s | 0.2 s |
| Zip | 3.7 MB | 13.7 MB |
| `links.json` | 165 MB | 165 MB |
| Server memory before, peak | 902 MB, 913 MB | 1,024 MB, 1,299 MB |

Other tests ran on the computer at the same time, so the times are upper
values. The server ran with the Dart VM, not as the compiled program. The
links repeat the same text, so a real zip is larger.

## Not checked

- A deployed server. It waits for the server deploy, and uses only the
  synthetic E2E account.
- Real GitHub and a passkey of a real device.
