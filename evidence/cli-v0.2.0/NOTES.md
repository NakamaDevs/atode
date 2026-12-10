## Evidence

This release adds `atode import goodlinks`
([#39](https://github.com/NakamaDevs/atode/issues/39), spec
`docs/specs/gh-39-goodlinks-import.md`). Every test uses a synthetic
library. No test started the real GoodLinks, and no file here holds a
link.

| Criteria | Proof | Result |
|---|---|---|
| GH39-AC1 to AC7, AC9 to AC15: read, page, retry, map | Unit tests with a fake `goodlinks` | Pass |
| GH39-AC17 to AC24: batches, backoff, pacing, halving, link limit | Unit tests with a counting sink, a fake clock, and a seeded random source | Pass |
| GH39-AC8, AC16, AC26 to AC32, AC34 to AC36, AC40: checkpoint, resume, lock, dry run | Tests of the import loop on a temporary folder; the lock test uses a second process | Pass |
| GH39-AC37, AC38, AC41, AC46: output, progress, sign-in, the `yes` question | Command tests with golden output | Pass |
| GH39-AC24, AC25, AC33, AC39, AC42: the compiled binary against a local server | `e2e-output.txt` | Pass, 7 of 7 |
| GH39-AC43: 150,000 links with 2,100 in one second | `slow-test-output.txt` | Pass |
| GH39-AC44, AC45: the owner's library | Owner steps | Not done |

Files:

- `e2e-output.txt`: the compiled `atode` and a compiled fake `goodlinks`
  with 1,000 synthetic links against a local server with a new database.
  The import stops at a link limit of 150, goes on after the limit is
  raised, and the server holds 995 links with their saved times, read
  times, favorites, and tags. A second run stores no new link. Ctrl-C
  gives exit code 130, and the same command goes on.
- `slow-test-output.txt`: 150,000 synthetic links in 596 pages and 1,809
  calls to a counting sink. Each link is sent one time, and the import
  adds 55 MB to the memory of the test process.

The package has 213 tests, and `mise run verify` passed before the push.

Known limits:

- The command shows the server URL and the profile before it writes, not
  the GitHub login. A token cannot read the name of its account.
- The import keeps the URL, the title, the saved time, the read time, the
  favorite state, and the tags. #41 decides the other fields.
- A link that the account already holds stays as it is (owner decision of
  2026-12-09).
- The macOS binary is not in the release (#50). On the Mac with GoodLinks,
  build it with `mise run cli:build`.

Not checked:

- The real `goodlinks` CLI. Its option names are confirmed from its help
  text (GoodLinks 4.1.2). One read-only request on 2026-12-09 got "Unable
  to reach the GoodLinks API", so its JSON output was not seen again.
- The same-second query with `--added-before` on a real library. The
  owner's dry run is its first real test. If GoodLinks does not go
  forward there, the import stops with a message and does not loop.
- The run time and the proxy limit of exe.dev in a long import.
- Production. The dry run and the real import on the owner's library are
  owner steps.
- The Linux binaries of this version in a container. The import needs
  macOS.
