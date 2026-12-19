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

Not measured here: frame times of the desktop and mobile apps in profile
mode.

- `data-layer.txt`: each run of the compiled tool.
- `web-list.txt`: the Chrome run at 6,000 pixels a second.
- `web-list-busy.txt`: the same run on the busy Mac.

The scenario in the repository scrolls 3,000 pixels a second, so a busy
Mac does not fail it.
