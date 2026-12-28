# Evidence for #169: a share that Android loses

Date: 2026-12-28. Both runs used the same script and Maestro flows, from
commit `2aae9468`. Each run used a new Android 15 emulator and a new install.
All links are synthetic.

The branch got a new base after the runs, so `2aae9468` is not in its
history. The same change is in the commit "docs(mobile): give each criterion
of the lost share spec its own block". The rebase did not change the mobile
app, the script, or the flows.

| APK | Commit | Command options | Output |
|---|---|---|---|
| Old code | `b359dbe9` | `--label before --timing-only --runs 6` | [old-code-output.txt](old-code-output.txt) |
| Fix | `2aae9468` | `--label fix --runs 6` | [fix-output.txt](fix-output.txt) |

Both release APKs have version 0.9.0 (900) and the same debug signing key.
The output files give the SHA-256 of each APK. They name the original folders
`build/evidence/mobile-share-before` and `build/evidence/mobile-share-fix`.
Here, the names of those screenshots start with `old-code-` and `fix-`.

## Timing case

Android makes the activity again after a share to the closed app.

| Delay | Old code: link saved | Fix: link saved |
|---|---|---|
| 0.1 s | 0 of 2 | 2 of 2 |
| 0.2 s | 0 of 2 | 2 of 2 |
| 0.3 s | 0 of 2 | 2 of 2 |
| Total | 0 of 6 | 6 of 6 |

The old code had one more run (run 2, 0.2 s). Android did not make the
activity again, so the run does not count. `old-code-timing-3.png` shows that
its link was saved.

## Other checks on the fix

These checks passed one time each:

- a share to the closed app and to the open app;
- two shares, one directly after the other, to the closed and the open app;
- no old message after the process ends and the app opens from the recent apps;
- each link in one row, and no old message, after a stop and a new start.

The flow `share_lost.yaml` runs only when a link is not in the list. Thus it
ran on the old code and not on the fix.

## Not proven

- A share in split screen, and a stop directly after a share.
- A physical device, and other Android versions.
- iOS: no iOS check ran for this change.
