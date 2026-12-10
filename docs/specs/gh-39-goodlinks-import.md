# GH-39 spec: `atode import goodlinks`

Issue: [#39](https://github.com/NakamaDevs/atode/issues/39).
Milestone: `CLI v1`. Release: `cli-v0.2.0`.

Status: [`cli-v0.2.0`](https://github.com/NakamaDevs/atode/releases/tag/cli-v0.2.0)
is released (2026-12-10). Its evidence is in `evidence/cli-v0.2.0/`. The
owner answered the open questions on 2026-12-09 (see
[Owner decisions](#owner-decisions)). The dry run and the real import on
the owner's library (GH39-AC44, GH39-AC45) are owner steps and are not
done. See [Owner steps](#owner-steps).

Sources: the research note
[`docs/research/2026-12-08-goodlinks-export.md`](../research/2026-12-08-goodlinks-export.md)
(#32, called "the note" below), the specs
[GH-34](gh-34-cli.md), [GH-38](gh-38-batch-changes.md),
[GH-27](gh-27-client-sign-in.md), [M9](m9-rate-limiting.md), and
[M11](m11-sync-changes.md), and the server code on main on 2026-12-09.
The GoodLinks facts come from the vendor pages
[GoodLinks CLI](https://goodlinks.app/help/cli/) and
[GoodLinks API](https://goodlinks.app/api/), and from the measured pass in
the note.

## Goal

A person with a GoodLinks library runs `atode import goodlinks` on the Mac
where GoodLinks runs. The command copies every link into the person's Atode
account, with its saved time, read time, favorite state, and tags. A library
of 148,120 links finishes in one unattended run of about 80 to 90 minutes.
If the run stops, the same command goes on from where it stopped. A second
run adds no link. `--dry-run` shows the counts first and sends nothing.

## Scope and non-goals

In scope:

- The command `atode import goodlinks` in `packages/atode_cli` (#34), and
  its library code in `lib/src/import/goodlinks/`, exported for the desktop
  app (#30).
- Reading with the official `goodlinks` CLI, `link search` only.
- Date paging, same-second handling, retries, checkpoint and resume, dry
  run, batches of at most 100 links, the #40 quota error, and the summary.
- The v1 field mapping. It is one function, so #41 can extend it.
- A fake `goodlinks` executable and a synthetic library generator for tests.

Non-goals:

- `summary`, `author`, `wordCount`, highlights, and article text. #41
  decides them.
- GoodLinks on iOS, the GoodLinks HTTP API, the MCP server, and the private
  `data.sqlite` file.
- An import from another service (Pocket, Instapaper, and others).
- A change to a link that Atode already holds. See open question 2.
- A new server endpoint. The note shows that `link.save` is sufficient.
- A progress screen in the desktop app or in Alfred.
- A sync back to GoodLinks. The importer never writes to GoodLinks.

## Owner decisions

The owner answered on 2026-12-09: "all recommended".

1. Import now with the v1 fields. A later pass reads GoodLinks again for
   new fields (#41).
2. A link that Atode already holds stays as it is, and the summary counts
   it as "already stored".
3. Before the first write, the command shows where it writes and the
   number of links, and waits for `yes` (GH39-AC46). The real import on
   production also waits until #40 is deployed with a limit above the
   library size. That second part is a rule for the person who runs the
   import: a token cannot read the limit of its account.

## What the build changed

- **The account has no name for a token.** The `account` endpoint of the
  server takes only the cookie of the web app (found in #34). So the
  command shows the server URL and the profile, not a GitHub login, and
  the checkpoint keeps a short mark of the token in place of an account
  id: the first 8 hexadecimal characters of its SHA-256. A rotated token
  therefore needs `--restart`, which is safe.
- **The option names are confirmed** from `goodlinks link search --help`
  of GoodLinks 4.1.2 on 2026-12-09: `--sort oldest-saved`, `--limit`
  (1 to 1,000), `--offset`, `--added-after`, and `--added-before` (ISO
  8601). The help names no output option, so JSON is the output.
- **The JSON shape is not confirmed again.** One read-only request on
  2026-12-09 got "Unable to reach the GoodLinks API", and the builder
  changed no GoodLinks setting. The parser follows the shape in the note.
- **A second with more links than a page is not held in memory.** Each
  request of the same-second read sends its links, and the importer keeps
  the IDs of that second to send each link one time.

- **The pager stops when GoodLinks does not go forward.** If a request
  for links after `T` gives links of `T` again, or if another `--offset`
  gives the same links, the import stops with exit code 3. A loop would
  follow, and the real same-second query is not tested.
- **Ctrl-C ends a wait.** A wait for GoodLinks or for the server ends at
  once on Ctrl-C. A `goodlinks` request that Ctrl-C ended is a stop, not a
  failure. Before the question, Ctrl-C ends the program in the usual way.
- **`--restart` deletes the checkpoint under the lock, after `yes`.** An
  answer of "no" loses nothing.
- **A mix of `429` and failures** has at most 10 tries for one batch.

## Owner steps

Do these on the Mac that has GoodLinks. GoodLinks must run, and Settings →
API must be on. Do step 4 only after the production server has a link
limit above the size of the library (`ATODE_MAX_LINKS_PER_ACCOUNT`, #40).

1. Build and install the CLI from `main` (a release has no macOS binary,
   #50):

   ```sh
   mise run cli:build
   install -m 755 build/cli/atode-macos-arm64 ~/.local/bin/atode
   atode --version
   ```

   The version must be `0.2.0`.

2. Sign in with a token of the production account:

   ```sh
   atode login --token --server <production URL>
   ```

3. Count the library. This sends nothing (GH39-AC44):

   ```sh
   caffeinate -i atode import goodlinks --dry-run
   ```

   `read` must agree with the size of the library. If the run stops with
   "goodlinks gave links of a second again" or "gave the same links for
   another --offset", do not go on: the same-second query does not work as
   the research note says, and the importer needs a change.

4. Import (GH39-AC45). The command shows the server and the count of step
   3, and waits for `yes`:

   ```sh
   caffeinate -i atode import goodlinks
   ```

   If it stops, run the same command again. Then run `atode sync`.

## Decisions

1. **Send to the server directly, not through the local queue.** #34 keeps
   a local copy and a push queue. A queue of 148,120 links adds disk use
   and a second resume state, and it adds no safety, because `save` is
   idempotent. The importer sends each batch through `AtodeApi.saveLinks`,
   and the next `atode sync` pulls the links into the local copy.
2. **The batch call is behind one interface.** `ImportSink.saveBatch`
   takes at most 100 links and returns one outcome for each. Today it calls
   `link.save` (GH-38 Decision 1). If the owner selects `link.push` in
   GH-38 open question 1, only this class changes.
3. **One GoodLinks page, then its batches, then the checkpoint.** The
   importer reads a page of 250, sends it in batches of at most 100, and
   writes the checkpoint only after the server accepted every batch of the
   page. A crash at any point repeats at most one page, and a repeat is
   harmless.
4. **`save`, not `update`.** `save` does not change a link that is already
   stored. `update` merges by change time, and an import could then change
   state that the person set in Atode.
5. **The dry run has its own checkpoint.** A dry run never moves the
   checkpoint of a real import.
6. **Skipped links are named by GoodLinks ID only.** No URL or title goes
   to the terminal, a log, or a file.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.
"The fake" is the fake `goodlinks` executable from
[Test doubles](#test-doubles). It serves only synthetic links.

### Read from GoodLinks

**GH39-AC1.** Given any import, then the importer starts `goodlinks` only
with the subcommand `link search`, with the arguments as a list and no
shell. It never starts `link add`, `link edit`, `link delete`,
`highlight edit`, `link content`, or `mcp-server`. Proof: unit test with a
process runner that fails on any other subcommand; integration test with
the fake, which exits with an error on any other subcommand.

**GH39-AC2.** Given no `--goodlinks-bin` option, then the importer uses
`/Applications/GoodLinks.app/Contents/MacOS/CLI/goodlinks`, and if that
file is absent, the first `goodlinks` on `PATH`. Given no executable, or an
operating system that is not macOS, then the command exits with code 1 and
a message that names GoodLinks for macOS 4.1 and Settings → API. A path
given with `--goodlinks-bin` is used on any system; the tests give their
fake that way. Proof: unit test.

**GH39-AC3.** Given a library of 1,000 links with different `addedAt`
times, when the import runs, then the first request is
`--sort oldest-saved --limit 250`, and each later request adds
`--added-after <addedAt of the last link, minus 1 second>`. No request has
`--offset`. The importer reads each link one time. Proof: unit test that
records the argument lists.

**GH39-AC4.** Given two pages that overlap by the links of one second,
then the importer drops each link whose `id` it already read at that
second, and counts no link twice. Proof: unit test with 3 links that share
the second on a page border.

**GH39-AC5.** Given a page that has `hasMore: false`, then the importer
sends that page and stops reading. Given an empty library, then it exits
with code 0 and all counts 0. Proof: unit test.

**GH39-AC6.** Given a link object with only the keys that every link has
(`id`, `url`, `deeplink`, `starred`, `highlighted`, `addedAt`, and
`modifiedAt`), and no `title`, `tags`, or `readAt`, then the importer
reads it. Given output that is not JSON, or a link with no `id`,
`url`, or `addedAt`, then the request counts as failed (GH39-AC10). Proof:
unit test of the parser.

### Same-second links

**GH39-AC7.** Given a page in which every link has the same `addedAt` `T`
and `hasMore` is true, then the importer reads that second with
`--added-after <T minus 1 s> --added-before <T plus 1 s> --limit 250` and
`--offset` 0, 250, 500, and so on, until `hasMore` is false. Then it goes
on with `--added-after <T>` and no offset. Proof: unit test of the argument
lists; integration test with the fake and 600 links in one second.

**GH39-AC8.** Given a library of 2,000 links in which 600 share one second
and 300 share another, then the import stores exactly 2,000 links. Proof:
integration test against the local server.

**GH39-AC9.** Given a same-second read in which one pass returns an `id`
two times (the order of equal times is not stable), then the importer
reads the second again from offset 0, at most 3 passes, until a pass has
no repeated `id`. It sends each link one time: a later pass sends only the
links that no pass gave before. If the third pass still has a repeat, it
goes on and prints a warning with the second and the number of distinct
links. Proof: unit test with a fake that changes the order between
requests.

### Retries on the GoodLinks side

**GH39-AC10.** Given a `goodlinks` request that exits with an error, gives
output that is not valid, or does not end in 120 seconds, then the
importer stops the process, waits 15 seconds, and sends the same request
again, at most 10 tries. `--goodlinks-retries` and `--goodlinks-pause`
change the numbers. Proof: unit test with a fake clock.

**GH39-AC11.** Given 10 failed tries for one request, then the import
stops with exit code 3. The checkpoint holds the last complete page. The
message shows the last line of the `goodlinks` error output and says that
the same command resumes. Proof: unit test.

**GH39-AC12.** Given that the first request of a run fails 3 times, then
the message also says to check that GoodLinks runs and that Settings → API
is on, because "Unable to reach the GoodLinks API" is the same text for a
slow answer and for an API that is off. Proof: unit test.

### Mapping

**GH39-AC13.** Given a GoodLinks link, then the mapper makes an Atode link
by this table, through the `Link` type of atode_core:

| GoodLinks | Atode |
|---|---|
| `url` | `url`, and `normalizedUrl` from `normalizeUrl` |
| `title`, or absent | `title`, or `""` |
| `addedAt` | `savedAt` |
| `readAt`, or absent | `readAt`, or null |
| `starred` | `favorite` |
| `tags`, or absent | `tags`, or an empty list; a path tag such as `a/b` stays one tag |
| (none) | `archivedAt` is null |
| (none) | `source` is `goodLinks` |

`id`, `deeplink`, `modifiedAt`, `highlighted`, `summary`, `author`, and
`wordCount` do not reach the server. Proof: unit test with a table of
synthetic links, which includes `starred: true` and a path tag, because the
owner's library has neither starred links nor highlights.

**GH39-AC14.** Given a URL that is not `http` or `https`, then the
importer does not send the link and counts it under `not-http`. Given a
link that atode_core refuses for another reason, then it counts the link
under `invalid`. One bad link never stops a batch. Proof: unit test.

**GH39-AC15.** Given an `addedAt` before 2000-01-01, then the importer
imports the link with that time and counts it under `suspect-date`. Proof:
unit test.

**GH39-AC16.** Given two GoodLinks links whose URLs give the same
normalized URL, then the importer sends both in the order it read them.
The server stores the older one and answers `created: false` for the
other, and the summary counts the other under "already stored". Proof:
integration test.

### Send to the server

**GH39-AC17.** Given a page of 250 mapped links, then the importer makes 3
calls of 100, 100, and 50 links through `ImportSink`. No call has more
than 100 links or more than 256 KiB of encoded links. Proof: unit test
with a counting sink.

**GH39-AC18.** Given `--batch-size N` with N from 1 to 100, then no call
has more than N links. Any other value exits with code 1. Proof: unit
test.

**GH39-AC19.** Given a call that gets a `429`, then the importer keeps the
batch, waits a random time from 0 to `min(300 s, 2 s × 2^n)` for try `n`,
and sends the batch again. A success sets `n` to 0. After 10 tries in a
row it stops with exit code 3 and a correct checkpoint. Proof: unit test
with a seeded random source and a fake clock.

**GH39-AC20.** Given a call that fails with a network error or a `5xx`
status, then the importer does the same as GH39-AC19 with at most 5 tries.
Given a `401` or a `403`, then it stops at once with exit code 2 and no
retry. A real import also checks the token with one read call before the
question and before the first `goodlinks` request. Proof: unit test.

**GH39-AC21.** Given one import run that makes more than 10 calls, then
the importer waits until 1 second has passed since the start of the call
before, from call 11 on (GH-38 Decision 4). Proof: unit test with a fake
clock.

**GH39-AC22.** Given a batch that the server refuses with
`InvalidSaveRequest`, then the importer cuts the batch in two halves and
sends each half, and repeats that until it finds each refused link. It
counts each one under `refused` and stores every other link of the batch.
It never reads the link number from the message text. Proof: integration
test with a sink that refuses one link.

**GH39-AC23.** Given an answer whose number of outcomes is not the number
of links sent, then the importer stops with exit code 3 and does not move
the checkpoint. Proof: unit test.

### Link quota (#40)

**GH39-AC24.** Given a batch that the server refuses because the account
would pass its link limit, then the importer stops at once, with no retry
and no halving. It does not move the checkpoint past the last complete
page. It exits with code 3, and with `--json` the error `code` is
`link_quota_exceeded`. The message states the limit, the number of links
that this run stored (with those of the page that did not finish), and
that the same command resumes after the limit is raised. The importer finds this error by its type, not by its text.
Proof: unit test with a sink that throws the #40 error; local E2E against
a server with a limit of 150.

**GH39-AC25.** Given a quota stop and then a higher limit, when the same
command runs, then it resumes from the checkpoint and finishes, and the
server holds each link one time. Proof: local E2E, which starts the
server again with a higher limit.

### Checkpoint and resume

**GH39-AC26.** Given a real import, then after each page whose batches
the server accepted, the importer writes
`<profile data folder>/import/goodlinks.json` with a write to a temporary
file and a rename. The file has mode `0600`. It holds only: a schema
number, the server URL, the mark of the token (see
[What the build changed](#what-the-build-changed)), the last `addedAt`,
the GoodLinks IDs read at that second, the counts, and the start, update,
and end times. It holds no URL, title, tag, or token. Proof: unit test that
reads the file after a run with synthetic links and searches it for each
URL, title, and tag.

**GH39-AC27.** Given an import that stopped after page 3 of 8, when the
same command runs, then the first request uses the `addedAt` of the
checkpoint minus 1 second, the importer drops the IDs in the checkpoint,
the summary counts continue from the checkpoint, and the server holds each
link one time at the end. Proof: integration test that fails the sink in
page 4 and then runs again.

**GH39-AC28.** Given a process that is killed between two batches of one
page, when the command runs again, then it reads that page again, the
server answers `created: false` for the links it already has, and the
total of "new" over both runs equals the number of distinct links. Proof:
integration test.

**GH39-AC29.** Given a stop inside a same-second read, then the checkpoint
is the one from before that second, and the next run reads the full second
again. Proof: unit test.

**GH39-AC30.** Given a checkpoint for another server or another token,
then the command stops with exit code 1 and names `--restart`.
Given `--restart`, then the importer deletes the checkpoint and reads from
the first link. Given a checkpoint with a schema number it does not know,
then it stops with exit code 1. Proof: unit test.

**GH39-AC31.** Given a checkpoint of a run that finished, when the command
runs again with no option, then it reads only the links added at or after
the last `addedAt`, and reports 0 new links if GoodLinks has none. The
counts of that run start at 0. Given
`--restart` after a full import, then it reads the full library and
reports 0 new links. Proof: integration test for both.

**GH39-AC32.** Given a second `atode import goodlinks` for the same
profile while one runs, then the second one exits with code 1 and says
that an import runs. A lock that a dead process left does not block a new
run: the lock is a lock of the operating system on the file
`import/goodlinks.lock`. Proof: unit test with a second process.

**GH39-AC33.** Given Ctrl-C (SIGINT), then the importer starts no new
request, leaves the last written checkpoint in place, prints the summary
up to that point, and exits with code 130. Proof: integration test that
sends the signal to the process.

### Dry run

**GH39-AC34.** Given `--dry-run`, then the importer reads and maps the
full library and makes no call that writes to the server. Proof: unit
test with a sink that fails on any call.

**GH39-AC35.** Given `--dry-run`, then the summary shows: links read,
links to send, skipped by reason, suspect dates, and the number of links
whose normalized URL another link of the library already has. It marks
the output as a dry run. It does not show "new" or "already stored".
After a dry run that went on from a checkpoint, that last number covers
only the links of the last run, and the summary says so. Proof: unit test
with golden output.

**GH39-AC36.** Given `--dry-run`, then the checkpoint is
`import/goodlinks.dry-run.json`, a stopped dry run resumes from it, and
the file of a real import does not change. A finished dry run deletes its
checkpoint, and writes its counts, with no link data, to
`import/goodlinks.dry-run-result.json` for GH39-AC46. Proof: unit test.

### Output and privacy

**GH39-AC37.** Given a real import that finished, then the summary shows:
read, new, already stored, skipped by reason (`not-http`, `invalid`,
`refused`), and suspect dates, and `read = new + already stored +
skipped`. With `--json` it is one document with `schema: atode.cli.v1`.
A run that stops before the end prints the same summary with the counts
of the checkpoint; with `--json` the summary is the `summary` field of
the error document on standard error. Proof: unit test with golden output
and a schema check.

**GH39-AC38.** Given a run, then progress goes to standard error, one
line for each page: pages read, links read, the `addedAt` date that the
run reached, and links sent. Before the first write, one line shows the
server and the profile. With `--json` or `--quiet` there is no progress.
Proof: unit test.

**GH39-AC46.** Given a real import with no `--yes`, then before the first
`goodlinks` request the command shows the server, the profile, and the
number of links to send from the last finished dry run for that server
and token (or that no dry run is on record), and waits for one line. Only
`yes` starts the import. Any other answer, or no input, exits with code 1
and sends nothing. With `--json`, a real import needs `--yes`. A dry run
asks nothing. Proof: unit test; local E2E.

**GH39-AC39.** Given any run, with any failure, then no URL, title, tag,
summary, or token is in standard output, standard error, the `--json`
output, an error message, or a file that stays on disk. A skipped link is
shown by its GoodLinks `id` only, and only with `--show-skipped`. Proof:
integration test that runs the import with synthetic links that hold
marker strings, forces each failure path, and then searches the captured
output and every file under a temporary `HOME` for the markers and the
token.

**GH39-AC40.** Given an import that ends, by success, failure, or signal,
then no temporary file from the importer stays on disk, and the importer
holds in memory at most one page, the IDs of one second, and one 64-bit
hash for each normalized URL. Proof: unit test of the files left; code
review for the memory rule.

**GH39-AC41.** Given no token for the profile, then the command exits
with code 2 before it starts `goodlinks`, and the message names
`atode login` and `atode login --token`. Proof: unit test.

### End to end

**GH39-AC42.** Given the local stack and the fake with 1,000 synthetic
links, which include a same-second group of 300, 5 URLs that are not
http, 10 read links, 10 starred links, and 20 links with tags, when the
E2E test runs `atode login --token` and then `atode import goodlinks`,
then `link.list` returns 995 links with the right saved times, read
times, favorites, and tags, and a second run reports 0 new. Proof: local
E2E (`mise run e2e`).

**GH39-AC43.** Given a synthetic library of 150,000 links with a
same-second group of 2,100, when the import runs against a counting sink,
then it finishes, sends each link one time, and adds less than 300 MB to
the memory of the test process, which also holds the test runner and the
synthetic library. Proof: integration test with the tag `slow`, run
before the release and not in each `verify`.

**GH39-AC44.** Given the owner's go-ahead, when the owner runs
`atode import goodlinks --dry-run` on the real library, then it reads at
least 148,120 links. Proof: manual. Evidence holds the summary counts
only.

**GH39-AC45.** Given the owner's second go-ahead, when the owner runs the
real import against production, then it finishes, and a second run
reports 0 new links. Proof: manual. Evidence holds the two summaries, the
run time, and the number of retries. It holds no link.

## End outputs

- `packages/atode_cli/lib/src/import/goodlinks/` and the command file,
  with a line under `Unreleased` in `packages/atode_cli/CHANGELOG.md`.
- `packages/atode_cli/test/import/goodlinks/`: the tests, the fake
  `goodlinks`, and the synthetic library generator.
- A `cli-v` release from the #15 workflow. The importer needs no new
  binary; it is part of `atode`.
- `docs/cli.md`: a section "Import from GoodLinks" with the conditions,
  the options, the exit codes, how to resume, and what the import drops.
- `evidence/cli-v<version>/`: the local E2E output, the `slow` test
  output, and the counts of the owner's dry run and real import.
- No server release. If #40 changes the server, #40 releases it.

## Validation plan

Tests that fail first, in this order:

1. Unit: the parser and the mapper (AC6, AC13 to AC15).
2. Unit: the pager with a recorded process runner: date paging, overlap,
   end, same second, unstable order (AC1, AC3 to AC5, AC7, AC9).
3. Unit: GoodLinks retries with a fake clock (AC10 to AC12).
4. Unit: the sender with a counting sink: batch size, backoff, pacing,
   halving, quota (AC17 to AC24).
5. Unit: the checkpoint and the lock (AC26, AC29 to AC32, AC36), the dry
   run (AC34, AC35), and the output (AC37, AC38, AC41).
6. Integration, the fake and the local server: AC8, AC16, AC22, AC25,
   AC27, AC28, AC31, AC33, AC39.
7. Local E2E: AC42. Then the `slow` test: AC43.

The full proof is AC42 in the local stack, then the owner's dry run
(AC44) and real import (AC45).

The release notes carry the local E2E output, the `slow` test output, and
the counts of AC44 and AC45. They carry no URL, title, tag, or token.

What no automatic test proves:

- The real `goodlinks` CLI. Every automatic test uses the fake. The fake
  copies the behavior that the note measured, so an error in the note is
  an error in the fake.
- The same-second query with `--added-before`. The note did not test that
  exact query. The owner's dry run is the first real test of it, and the
  library has five such seconds.
- The order of links that share one second. AC9 guards against one
  failure form. A count below 148,120 in the dry run is the signal for
  another.
- The run time and the number of slow answers against the real library.
- The proxy limit of exe.dev during a long import. GH-38's probe measures
  it.

## Design notes

### Command

```text
atode import goodlinks [--dry-run] [--restart] [--yes] [--show-skipped]
                       [--batch-size <1-100>] [--page-size <1-1000>]
                       [--goodlinks-bin <path>]
                       [--goodlinks-retries <n>] [--goodlinks-pause <s>]
                       [--profile <name>] [--json] [--quiet]
```

Defaults: page size 250, batch size 100, 10 retries, 15 s pause. The
note measured that a 1,000-link page times out, so `docs/cli.md` advises
against a page size over 250.

Exit codes are those of GH34-AC17: 0 success, 1 usage error, 2 sign-in
error, 3 network, server, or GoodLinks error (which includes the quota
stop). 130 is a stop by SIGINT.

Before the build, the builder reads `goodlinks link search --help` (help
only, which reads no link) and records the exact option names, the time
format of `--added-after`, and how the CLI selects JSON output in this
spec. If a name is different from this spec, the spec changes first.

### Parts

```text
lib/src/import/goodlinks/
  goodlinks_cli.dart       starts the process; timeout; parses a page
  goodlinks_pager.dart     date paging, overlap, same-second read
  goodlinks_mapper.dart    one GoodLinks link to Result<Link, SkipReason>
  import_sink.dart         ImportSink; ServerImportSink over AtodeService
  import_sender.dart       batches, backoff, pacing, halving, quota
  import_checkpoint.dart   read, write, lock
  goodlinks_import.dart    the loop; counts; the summary
lib/src/cli/import_goodlinks.dart   the command: options, question, output
```

`GoodLinksImport` takes its process runner, sink, clock, random source,
and folder as arguments. The command and, later, the desktop app give the
real ones. The tests give fakes.

### The loop

```text
checkpoint = load, or start
loop:
  page = pager.next(checkpoint.cursor)      # with GoodLinks retries
  if page is all one second and hasMore:
      page = pager.readSecond(T)            # offsets, up to 3 passes
      next cursor = (T, no IDs, exclusive)
  else:
      next cursor = (last addedAt, IDs at that second, overlap)
  links = page minus the IDs of checkpoint.cursor
  for each link: map; count a skip, or add to the list
  if not dry run: sender.send(list)         # batches of at most 100
  checkpoint = next cursor and counts; write
  stop when hasMore is false
```

The cursor has two forms. After a normal page it is `(T, ids)`: the next
request is `--added-after <T minus 1 s>`, and the importer drops `ids`.
After a full same-second read it is `(T, exclusive)`: the next request is
`--added-after <T>`, because `--added-after` is strict and every link of
`T` is read.

A normal page can end inside a second that has more than 250 links. The
next page is then all one second, and the same-second rule takes over. So
the rule needs no special case for a page border.

### Sign-in

The importer has no sign-in code. It asks the #34 `TokenVault` for the
token of the profile and gives it to `atode_client`. Client sign-in is
moving to WorkOS AuthKit (owner direction, relayed by the coordinator on
2026-12-08), so [GH-27](gh-27-client-sign-in.md) can change. Any sign-in
that puts a token in the vault is sufficient. Until the new sign-in
ships, the import works with the pasted token of GH34-AC5
(`atode login --token`) or with `ATODE_TOKEN` (GH34-AC7). The tests use
only the pasted token, so they do not depend on the sign-in work.

### Server calls and limits

- `link.save` takes at most 100 links (`LinkEndpoint.maxSaveBatch`) and
  answers one `SaveOutcome` with `created` for each. It keeps `savedAt`,
  `readAt`, `tags`, and `favorite` for a new link. It does not change a
  stored link. A tombstone stays deleted unless `savedAt` is later than
  the delete (M11-AC13), so the import does not bring back a link that
  the person deleted in Atode after its GoodLinks save time.
- One invalid link fails the full call (`InvalidSaveRequest`). The
  importer checks each link with the same atode_core code first, so a
  refusal means that the CLI and the server have different versions.
  AC22 covers it.
- M9 allows 300 calls in 60 seconds for each token. The exe.dev proxy
  passes about 1 POST each second for each address after a first burst
  (GH-38). A page takes about 8 seconds to read and makes 3 calls, so the
  import stays below both limits. AC19 and AC21 cover the case that it
  does not.
- `serverpod_client` gives only `message` and `statusCode` for a `429`,
  so the importer cannot read `Retry-After` (GH-38 Research). It uses the
  backoff of GH-38 Decision 3.
- Expected load for the owner's library: 593 pages, about 1,780 calls,
  about 80 minutes of GoodLinks time (the note, section 4).

### The #40 quota

[GH-40](gh-40-link-quota.md) defines the error. `save` refuses a call
that would pass the limit, stores nothing from it, and throws the typed
exception `LinkQuotaExceeded` with `message`, `limit`, and `liveLinks`
(the count before the call), with status 400 (GH40-AC13). The importer
catches that type and shows `limit` and `liveLinks` from its fields. It
does not read the message text. #40 is on main, and the local E2E proves
AC24 and AC25 against a real server.

A call that adds no new link is never refused (GH-40 Decision 3). So a
run over a library that is already stored finishes also when the account
is at its limit.

Because the server refuses the full call, an import that reaches the
limit stops with as many as 99 free places. That is correct: the person
must raise the limit or remove links in either case. `account.maxLinks`
can give one account its own limit (GH-40 Decision 5).

A later change can make the dry run say "this import passes your limit"
before any write, if a client call gives the limit and the count. This
spec does not require it.

### Field mapping and #41

The table of AC13 is the v1 mapping, and it is the full list of fields
that the server can keep today. `summary`, `author`, `wordCount`,
highlights, and article text wait for #41. The mapper is the only code
that knows the fields. When #41 adds a field, the change is: one column
on the server, one line in the mapper, one row in AC13.

A later pass for new fields must read GoodLinks again, because the
checkpoint keeps no link data. It also needs a server call that can add
data to a stored link, which `save` cannot do. That pass is part of the
#41 work, not of this issue.

### Test doubles

- **Process runner fake** (unit tests): returns recorded pages for
  argument lists, and fails on an unknown subcommand.
- **The fake `goodlinks`** (integration and E2E): a small Dart program,
  compiled in the test setup. It reads a synthetic library that the
  generator makes from a seed, and it copies the measured behavior:
  `--limit` from 1 to 1,000, `--offset`, `--sort oldest-saved`, a strict
  `--added-after` and `--added-before`, one-second times, absent keys for
  null fields, and `hasMore`. Environment variables make it fail request
  `n`, answer slowly, or change the order of equal times. It exits with
  an error on any subcommand other than `link search`.
- **The generator** makes URLs under `https://example.com/`,
  `https://example.org/`, and `https://example.net/`, with titles such as
  `Synthetic link 000123`. No fixture comes from a real library.

No test starts the real `goodlinks`, and no test runs when
`/Applications/GoodLinks.app` is the selected executable: the test setup
always gives `--goodlinks-bin` with the path of the fake.

### Security and privacy

- The token comes from the vault, is never an argument, and is never
  logged (GH34-AC6).
- The importer starts `goodlinks` with an argument list. No value from
  the library goes into a shell.
- An import is a full reading history. The importer streams, and it keeps
  only the checkpoint. The checkpoint has GoodLinks IDs and one time,
  with mode `0600` in a folder of mode `0700`.
- The local copy of #34 gets the links later, through `atode sync`. Its
  rules are in GH34-AC9.
- There is no debug dump. If a later change adds one, it goes to a
  temporary folder and is deleted at the end (the note, section 9).

## Dependencies and order

1. **#34**: the package, `AtodeService`, the vault, profiles, `--json`,
   and the exit codes. The build of #39 starts after #34 is on main. The
   parser, mapper, pager, and sender have no #34 code in them, so a
   builder can write them first if #34 is late.
2. **#38**: no blocker. The importer uses `link.save` now and follows
   GH-38's backoff and pacing rules. If #38 adds `link.push`, only
   `ServerImportSink` changes.
3. **#40**: no blocker for the build. AC24 and AC25 get their
   integration tests when #40 is on main. The real import (AC45) should
   wait for #40, with a limit above the library size.
4. **#41**: no blocker. The import can run with the v1 mapping. See open
   question 1.
5. **The client sign-in work** (GH-27, moving to WorkOS AuthKit): no
   blocker, because of the pasted token.
6. **#15**: the release workflow.

GH34-AC20 to AC22 describe the same importer in three criteria. This
spec replaces them. It is narrower in one point: it allows `link search`
only, as #39 states.

## Risks

- **GoodLinks changes its CLI.** An option name or the JSON shape can
  change in any release. The importer stops with a clear message on
  output that it cannot read (AC6, AC11), and the fix is in two files.
- **The same-second query is not tested on real data.** If
  `--added-before` behaves in another way, the import can read too few
  links in the five large seconds of 2012. The dry run count shows it
  before any write.
- **The order of equal times is not stable.** Offsets inside one second
  can then skip a link. AC9 reads again when it sees a repeat. A skip
  with no repeat is possible in theory; the dry run count is the check.
- **The Mac sleeps in an 80-minute run.** The run then fails on a
  request and resumes later. `docs/cli.md` advises `caffeinate -i atode
  import goodlinks`.
- **A link changes in GoodLinks in the run.** A link that the person
  adds comes last and is read. A link that the person deletes is not
  read. A link whose saved time changes can be read two times, which is
  harmless, or not at all.
- **Duplicates lose state.** The library has 1,456 URLs that differ only
  in case, a trailing `/`, or a fragment. The older link wins, and the
  read time, tags, and favorite state of the newer one are dropped. See
  open question 2.
- **Version skew.** A CLI with an older atode_core than the server can
  send a link that the server refuses. AC22 limits the cost to that one
  link.
- **A wrong account.** An import into the wrong account is hard to undo:
  148,120 deletes leave 148,120 tombstones. The command prints the
  GitHub login and the server before the first write, and AC30 stops a
  checkpoint from another account. See open question 3.

## Open questions for the owner

1. **Import now with the v1 fields, or wait for #41?**
   (a) Import now with URL, title, times, favorite, and tags. If #41
   keeps more fields, a later pass reads GoodLinks again and adds them.
   (b) Decide #41 first, then import one time with all fields.
   **Recommendation: (a).** The v1 fields are all that Atode shows today,
   a second read is about 80 minutes with no manual work, and (b) holds
   the import behind a server change.
2. **What happens to a link that Atode already holds?** This covers a
   link that you saved in Atode before the import, and the 1,456
   duplicate URLs in the library.
   (a) Leave the stored link as it is, and count it as "already stored".
   (b) Merge: keep the oldest saved time, a read time if one of the two
   has it, favorite if one of the two has it, and the tags of both.
   **Recommendation: (a) for this release.** It needs no new server
   behavior, and it can not change state that you set in Atode. (b) is a
   good follow-up issue if the counts show that many read links lose
   their read time.
3. **Which guard do you want before the first write to production?**
   (a) None: the command prints the account and starts.
   (b) The command prints the account, the server, and the number of
   links to send, and waits for `yes`, unless `--yes` is given.
   (c) As (b), and the real import also waits until #40 is deployed with
   a limit above the library size.
   **Recommendation: (c).** A dry run and a real run are then two clear
   go-aheads, and a client fault can not fill the disk.
