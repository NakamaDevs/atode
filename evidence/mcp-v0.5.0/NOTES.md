## Evidence

The local MCP server is `atode mcp serve` in the CLI binary. This release
keeps each link of its profile in one of 256 bucket files
([#77](https://github.com/NakamaDevs/atode/issues/77)). The server reads
the library one time. After that a list or a search reads only the
bucket files that changed. The first start after the update moves the
links of the old file. The spec is `docs/specs/gh-77-scale.md`, Part 5
(GH77-AC46 to AC57). The tools do not change.

The release also sends the build `cli/<version>` with each sync pull
(#77) and has the queue of `atode` values in the sync (#73, #82).

| Check | Result | File |
|---|---|---|
| Local E2E (`mise run e2e`, local server, headless Chrome, synthetic data): 86 passed, 3 skipped, 0 failed. The scenario `gh29_mcp_test.dart` drives `atode mcp serve` on a real local server. | Passed | `e2e-output.txt` |
| `dart run tool/profile_scale.dart` with 150,000 synthetic links of about 1 KiB of attributes: one save 62 ms to 64 ms (one file: 3.1 s), one change by URL 25 ms, first list 3.9 s, list again 11 ms, list after a save 66 ms, move of the old file 16.3 s. | Measured | `profile-scale-output.txt` |

`mise run verify` passed on the version commit.

Known limits:

- Update the CLI, the MCP server, and the desktop app together. An older
  version shows no links in a profile that a new version moved. It loses
  no data.
- A one-shot `atode list`, `atode search`, or a command with a ref reads
  every link: about 4 s with 150,000 links. A command with a URL reads
  one bucket file.
- The first use after the update moves the old file: about 16 s for
  150,000 links, with about 1.4 GiB of memory at the most.
- The numbers are from `dart run` on a MacBook, not from the released
  binary.
- The tests of the move, the private file modes, and the two-program
  case (GH77-AC46, AC47, AC50, AC53, AC54) were written after the code.
  They passed on their first run.
- The commit line in each file is the local commit before the rebase on
  `main`. The code of this component is the same.
