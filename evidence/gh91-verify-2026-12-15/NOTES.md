# GH-91 verify times, 2026-12-15

All runs on the owner's Mac, in the worktree of #91, with other agents at
work on the same machine.

| Run | Result |
|---|---|
| Before: every verify step, one after another (`tv1`) | 544 s; `scripts:test` 249 s, `dart:test` 251 s |
| Before: `mise run verify` in the push lock, with the stall limit (`b4fb748c`) | 570 s |
| After: `mise run verify`, 5 trials (`4835f363`) | 200, 207, 204, 193, 200 s; no failure, no stop |

In each trial, all 41 Python test modules and all 14 Dart members passed,
and every verify task ran. `verify-times.txt` has the times of each step,
member, and module.

The server tests take longer in parallel (159 s against 135 s alone), but
they are now the longest lane, so verify ends shortly after them.

Not measured: verify inside the push lock with no other load.
