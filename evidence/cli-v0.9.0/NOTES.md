## Evidence

One-shot commands are fast with a large library
([#95](https://github.com/NakamaDevs/atode/issues/95), spec
`docs/specs/gh-95-cli-large-library.md`).

`mise run cli:scale` fills a new temporary profile with 150,000 synthetic
links, each with about 1 KiB of attributes. It runs each command as a new
process and takes the median. MacBook with Apple M1 Max, macOS 27.3.

| Command | Before (0.8.2) | 0.9.0 |
|---|---|---|
| `atode list` | 4,097 ms | 35 ms |
| `atode search`, one match | 4,191 ms | 139 ms |
| `atode search`, every link matches | 4,234 ms | 136 ms |
| `atode search`, no match | 4,157 ms | 127 ms |
| Alfred search, one match | 4,168 ms | 135 ms |
| `atode read <ref>`, `atode unread <ref>` | 4,275 ms | 298 ms |
| First `atode list` with no index file, one run | 4,435 ms | 1,436 ms |
| `atode list --all --limit 0`, one run | 5,133 ms | 4,971 ms |

The two programs print the same text for each list and search.

| Check | Result | File |
|---|---|---|
| GH95-AC1: each median is less than 1 second | Passed | `cli-scale-output.txt` |
| GH95-AC2 to GH95-AC5: unit tests, with a comparison to a full read | Passed | in `mise run verify` |
| E2E on a local server: the CLI, the Alfred workflow, and the MCP server | Passed | `e2e-output.txt` |

Known limits:

- The first command after the update, or after a large sync, makes the file
  `links.index` again. That takes 1 to 3 seconds with 150,000 links.
- `--limit 0` reads each link that it prints, so it is not faster.
- Other programs used the computer during the measurement. The load average
  was 36 at the start. The times of 0.8.2 are from one run of each command.
- 0.8.1 and 0.8.2 were not released, so this release also has their changes.

### Not checked

- The owner's profile. Each number is from synthetic links.
- The time on Linux. The unit tests run there, the time measurement does not.
- The binary of the release workflow. The measured program is a local build
  of the same source.

### Changes after this evidence

After these measurements, `45c3e165` changed `packages/atode_sync`, which
the CLI uses ([#111](https://github.com/NakamaDevs/atode/issues/111)): a link
that is saved again with no connection keeps its fields. The check
GH111-AC7, a save again with the CLI and no server, passed with that change.
The file is `evidence/server-v0.16.1/e2e-rerun-output.txt`. The measurements
above are from before that change.
