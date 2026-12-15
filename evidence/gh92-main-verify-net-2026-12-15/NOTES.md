# GH-92 proof of the net (GH92-AC10), 2026-12-15

`main-verify.yml` reached main in `fbd537da`.

## Push runs, 5 in a row, all passed

| Run | Commit | Started (UTC) | Ended (UTC) |
|---|---|---|---|
| https://github.com/NakamaDevs/atode/actions/runs/49605551753 | `fbd537da` | 17:41:32 | 17:48:23 |
| https://github.com/NakamaDevs/atode/actions/runs/49607468472 | `de5cd2db` | 17:50:47 | 17:58:52 |
| https://github.com/NakamaDevs/atode/actions/runs/49608190060 | `43e376e9` | 17:54:14 | 18:06:17 |
| https://github.com/NakamaDevs/atode/actions/runs/49609390671 | `40839ebb` | 18:00:04 | 18:12:07 |
| https://github.com/NakamaDevs/atode/actions/runs/49614287473 | `cffdc1c1` | 18:23:38 | 18:29:57 |

The `Verify main` job of the first run took 6 min 36 s. The times include
the wait in the concurrency group: a run starts when the run before it ends.

## Alert test

- https://github.com/NakamaDevs/atode/actions/runs/49607057115
  (`workflow_dispatch`, `alert_test` true) failed on purpose. The alert job
  made the label `main-verify` and opened #93, "main verify failed",
  assigned to the owner, with the commit, the job, the run, and the alert
  test note.
- The next push run that passed (49607468472, `de5cd2db`) commented on #93
  and closed it.

## Not done

The default token cannot add a project item, so #93 was not in the project
(GH92-AC8).

## Phase 3: the Dart selection (GH92-AC11 to AC16)

The selection reached main in `38b1a079`. `phase3-times.txt` has the raw
lines.

| Run | Time |
|---|---|
| Verify before phase 3, in the lock (#91 parallel runs, every member) | 200 to 217 s |
| Verify with an empty change, 3 runs (no Dart member) | 108, 109, 108 s |

All 42 Python test modules passed in each run. The net run on `38b1a079`
passed and ran every member (`ATODE_DART_TEST_ALL=1`).

With no Dart member to test, the Python script tests are the longest step
of verify.
