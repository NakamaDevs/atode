## Evidence

This release keeps only the links near the screen in memory
([#108](https://github.com/NakamaDevs/atode/issues/108)). The list opens at
once in a large library, and it keeps its place. The spec is
`docs/specs/gh-108-large-lists.md`.

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` (analyze, widget tests, Pigeon output): 120 passed, 8 skipped | Passed | `mobile-check-output.txt` |
| `mise run mobile:check` again on `f7a4be87`, with the #95, #102, #111 changes: 120 passed, 8 skipped | Passed | `mobile-check-output-f7a4be87.txt` |
| `mise run mobile:check` again on `dcb07e16` (commit `655da76d`): 120 passed, 8 skipped. The first run in parallel with `desktop:check` stopped before the tests: Flutter could not write `build/unit_test_assets/packages/material_ui/shaders/ink_sparkle.frag`. The second run alone passed | Passed | `mobile-check-output-dcb07e16.txt` |
| `mise run mobile:check` on `d64e146b`, with #133: 120 passed, 8 skipped | Passed | `mobile-check-output-d64e146b.txt` |
| First release run of `ee6026a6`: the test GH95-AC3 of `atode_local_io` timed out after 30 s; nothing was published (#142) | Failed | https://github.com/NakamaDevs/atode/actions/runs/51919739496 |
| Second release run of `ee6026a6` | Passed | https://github.com/NakamaDevs/atode/actions/runs/51920855626 |
| Profile build on the Android emulator, 150,000 links: load 18 ms (before 2,115 ms); 20 far jumps end (before: no end after 100 s, 1.6 GiB) | Measured | `list-profile-android.txt` |

Known limits:

- An ordinary scroll is not faster than before. The slowest 5% of the
  frames take 14.5 ms to build (before 10.2 ms), as the pages load during
  the scroll.
- The first start after the update makes the index: 1.7 s with 150,000
  links on the emulator.

### Not checked

- A real iPhone or Android phone. The emulator draws with a software GPU,
  so it says nothing about the drawing speed of a phone.
- The update of an installed 0.7.4 on a phone.
- `mise run mobile:e2e` and `mise run mobile:e2e:ios` on this version.
