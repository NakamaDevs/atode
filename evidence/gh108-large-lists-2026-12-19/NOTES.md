# GH-108: large lists, 2026-12-19

Synthetic links only. `d150` and `d300` have 150,000 and 300,000 links with
about 1 KiB of attributes. `n300` has 300,000 links with no attributes.

| Step | 150,000 before | 150,000 after | 300,000 before | 300,000 after |
|---|---|---|---|---|
| First list, or first page with a stored index | 4,871 ms | 55 to 202 ms | 9,840 ms | 66 to 208 ms |
| Find 500 stored links, first time in a process | 1,171 ms | 233 to 663 ms | 2,359 ms | 439 to 1,019 ms |
| Peak memory | 818 MiB | 91 to 99 MiB | 1,667 MiB | 129 to 143 MiB |

The numbers after the change are from five runs, three processes at a time.
The numbers before are from one run.

| Desktop, debug test | Rows of the jump | Time |
|---|---|---|
| Before | 2,000 | 14,427 ms |
| After | 150,000 | 119 ms |

| Web, headless Chrome, 150,000 links | Result |
|---|---|
| Scroll of 6,000 pixels a second to 1,500 links | 16.7 ms a frame, no wait, no empty row |
| The same scroll while other tests ran (load average 93) | 35 of 793 frames waited for a page; the slowest call took 1.7 s |
| Most rows in the page | 60 |
| Reload at link 3,000 | the same link at the same pixel |

| macOS, profile build, 150,000 links | Before | After |
|---|---|---|
| Load with a stored index | 1,415 ms | 14 ms |
| Load that makes the index | no index | 504 ms |
| Scroll of 3,000 pixels a second, build time of a frame, median / p95 / max | 0.5 / 2.4 / 3.9 ms | 0.7 / 2.5 / 10.4 ms |
| Scroll of 20,000 pixels a second, build time of a frame, median / p95 / max | 1.7 / 3.3 / 5.1 ms | 1.5 / 3.1 / 15.3 ms |
| 20 jumps to far places | stopped after more than 64 s with no end, at 11.7 GiB of memory | finished, slowest build 49.9 ms |
| Memory after the scrolls | 305 MiB | 254 MiB |

One run each. No scroll has a frame over 16.7 ms, before or after. A far
jump takes one slow frame of 36 to 50 ms.

| Android emulator, profile build, 150,000 links | Before | After |
|---|---|---|
| Load with a stored index | 2,115 ms | 18 ms |
| Load that makes the index | no index | 1,746 ms |
| Scroll of 3,000 pixels a second, build time of a frame, median / p95 | 1.6 / 10.2 ms | 1.2 / 14.5 ms |
| Scroll of 20,000 pixels a second, build time of a frame, median / p95 | 3.2 / 16.9 ms | 3.2 / 19.6 ms |
| 20 jumps to far places | stopped after more than 100 s with no end, at 1.6 GiB of memory | finished, slowest build 21.0 ms |
| Memory after the scrolls | 347 MiB | 275 MiB |

One run each, on a Mac with other work. An ordinary scroll is not faster
than before: the pages load during the scroll, and the p95 is a little
higher. The emulator draws with a software GPU, so its raster times say
nothing about a phone.

Not measured: an iPhone. Flutter has no profile mode on the iOS simulator.

- `data-layer.txt`: each run of the compiled tool.
- `macos.txt`: both runs on macOS.
- `android.txt`: both runs on the Android emulator.
- `web-list.txt`: the Chrome run at 6,000 pixels a second.
- `web-list-busy.txt`: the same run on the busy Mac.

The scenario in the repository scrolls 3,000 pixels a second, so a busy
Mac does not fail it.
