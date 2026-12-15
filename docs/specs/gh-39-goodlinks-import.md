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
[GH-53](gh-53-client-sign-in.md), [M9](m9-rate-limiting.md), and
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

```gherkin
Scenario: GH39-AC1 Read GoodLinks without changing it
  Given an import needs to start goodlinks
  When the importer requests library data
  Then it uses only link search and highlight search (GH-41), with an argument list and no shell
  And it never starts link add, link edit, link delete, highlight edit, link content or mcp-server
```

Proof: unit test with a process runner that fails on any other subcommand;
integration test with the fake, which exits with an error on any other
subcommand.

```gherkin
Scenario: GH39-AC2 Locate GoodLinks on macOS
  Given I supplied no --goodlinks-bin option
  When the importer looks for goodlinks
  Then it first tries /Applications/GoodLinks.app/Contents/MacOS/CLI/goodlinks
  And if absent it uses the first goodlinks on PATH
  And a missing executable or non-macOS host causes exit code 1
  And the error names GoodLinks for macOS 4.1 and Settings → API

Scenario: GH39-AC2 Use an explicit GoodLinks executable
  Given I supplied --goodlinks-bin
  When I start the importer on any system
  Then it uses that path, including the fake in tests
```

Proof: unit test.

```gherkin
Scenario: GH39-AC3 Page through distinct save times
  Given the library has 1,000 links with distinct addedAt times
  When the import runs
  Then the first request uses --sort oldest-saved --limit <page size, default 1000>
  And later requests add --added-after <addedAt of the last link, minus 1 second>
  And no request uses --offset and the importer reads each link once
```

Proof: unit test that records the argument lists.

```gherkin
Scenario: GH39-AC4 Remove duplicates from overlapping pages
  Given two pages overlap by one second
  When the importer reads the second page
  Then it drops each id already seen at that second and counts no link twice
```

Proof: unit test with 3 links that share
the second on a page border.

```gherkin
Scenario: GH39-AC5 Stop after the final page
  Given a page has hasMore: false
  When the importer processes it
  Then it sends that page and stops reading

Scenario: GH39-AC5 Finish with an empty library
  Given GoodLinks has no links
  When the importer runs
  Then it exits with code 0 and every count is 0
```

Proof: unit test.

```gherkin
Scenario: GH39-AC6 Accept missing optional fields
  Given a link contains only id, url, deeplink, starred, highlighted, addedAt and modifiedAt
  When the importer reads it
  Then it accepts the link without title, tags or readAt

Scenario: GH39-AC6 Treat invalid output as a failed request
  Given the output is not JSON or a link lacks id, url or addedAt
  When the importer parses the response
  Then it treats the request as failed under GH39-AC10
```

Proof: unit test of the parser.

### Same-second links

```gherkin
Scenario: GH39-AC7 Page within a crowded second
  Given all links on a page have addedAt T and hasMore is true
  When the importer reads that second
  Then it uses --added-after <T minus 1 s> --added-before <T plus 1 s> --limit <page size>
  And --offset advances by the page size until hasMore is false
  And a link that the importer gave before is not given again
  And the next request uses --added-after <T> without an offset
```

Proof: unit test of the argument lists; integration test with the fake and
600 links in one second.

```gherkin
Scenario: GH39-AC8 Import multiple crowded seconds
  Given the library has 2,000 links with 600 in one second and 300 in another
  When the import completes
  Then it stores exactly 2,000 links
```

Proof: integration test against the local server.

```gherkin
Scenario: GH39-AC9 Retry unstable same-second ordering
  Given one pass through a second returns an id twice
  When the importer repeats the read from offset 0
  Then it stops at the first pass without repeated IDs or after 3 passes
  And later passes send only previously unseen links so each goes once
  And after a third pass with repeats it warns with the second and distinct count and continues
```

Proof: unit test with a fake that changes the order between
requests.

### Retries on the GoodLinks side

```gherkin
Scenario: GH39-AC10 Retry a failed GoodLinks request
  Given goodlinks exits with an error, returns invalid output or runs longer than 120 seconds
  When the importer handles the failure
  Then it stops the process, waits 15 seconds and repeats the same request up to 10 tries
  And --goodlinks-retries and --goodlinks-pause override the limits
```

Proof: unit test with a fake clock.

```gherkin
Scenario: GH39-AC11 Preserve the last complete page on failure
  Given one GoodLinks request failed 10 times
  When the importer stops
  Then it exits with code 3 and keeps the last complete page in the checkpoint
  And it prints the last line of goodlinks error output and explains that the same command resumes
```

Proof: unit test.

```gherkin
Scenario: GH39-AC12 Suggest checking the API
  Given the first request of a run fails 3 times
  When the importer prints its message
  Then it also asks me to check that GoodLinks is running and Settings → API is on
```

"Unable to reach the GoodLinks API" can indicate a slow response or a disabled API.

Proof: unit test.

### Mapping

```gherkin
Scenario: GH39-AC13 Map GoodLinks fields to an Atode link
  Given the importer has a GoodLinks link
  When the mapper constructs an atode_core Link
  Then the mapper applies these field rules
    | GoodLinks | Atode                                   |
    | url       | url and normalizedUrl from normalizeUrl |
    | title     | title or "" if absent                   |
    | addedAt   | savedAt                                 |
    | readAt    | readAt or null if absent                |
    | starred   | favorite                                |
    | tags      | tags or an empty list if absent         |
    | (none)    | archivedAt is null                      |
    | (none)    | source is goodLinks                     |
  And a path tag such as a/b stays one tag
  And id, deeplink, modifiedAt, highlighted, summary, author and wordCount never reach the server
```

Proof: unit test with a table of synthetic links, which includes `starred:
true` and a path tag, because the owner's library has neither starred links
nor highlights.

```gherkin
Scenario: GH39-AC14 Skip invalid individual links
  Given a batch includes bad links
  When the importer maps the batch
  Then it skips URLs outside http and https under not-http
  And it counts other atode_core refusals under invalid
  And one bad link never stops the batch
```

Proof: unit test.

```gherkin
Scenario: GH39-AC15 Keep an early save date
  Given a link has addedAt before 2000-01-01
  When the importer maps it
  Then it imports the original time and counts the link under suspect-date
```

Proof: unit test.

```gherkin
Scenario: GH39-AC16 Keep the earlier normalized duplicate
  Given two GoodLinks URLs normalize to the same key
  When the importer sends both in read order
  Then the server stores the older one and returns created: false for the other
  And the summary counts the other under "already stored"
```

Proof: integration test.

### Send to the server

```gherkin
Scenario: GH39-AC17 Split a mapped page by count and size
  Given the importer has a page of 250 mapped links
  When it sends the page through ImportSink
  Then the page takes 3 calls of 100, 100 and 50 links when within the byte limit
  And no call exceeds 100 links or 256 KiB of encoded links
```

Proof: unit test with a counting sink.

```gherkin
Scenario: GH39-AC18 Validate the batch size
  Given I set --batch-size N
  When the import starts
  Then values from 1 to 100 limit each call to N links
  And any other value exits with code 1
```

Proof: unit test.

```gherkin
Scenario: GH39-AC19 Retain the batch on rate limiting
  Given the server returns 429
  When the importer retries the batch
  Then it keeps the batch for retry
  And the delay for try n is random from 0 to min(300 s, 2 s × 2^n)
  And a success resets n to 0
  And after 10 consecutive tries it stops with code 3 and a correct checkpoint
```

Proof: unit test with a seeded random source and a fake clock.

```gherkin
Scenario: GH39-AC20 Retry transient errors only
  Given a call fails with a network error or 5xx status
  When the importer handles it
  Then it follows GH39-AC19 with at most 5 tries

Scenario: GH39-AC20 Check authorization before starting
  Given the importer will write to the server
  When a real import starts
  Then it checks the token with one read before the question and the first goodlinks request
  And a 401 or 403 stops the import immediately with code 2 and no retry
```

Proof: unit test.

```gherkin
Scenario: GH39-AC21 Pace requests after the tenth call
  Given a run needs more than 10 calls
  When the importer starts call 11 or later
  Then at least 1 second has passed since the previous call started (GH-38 Decision 4)
```

Proof: unit test with a fake clock.

```gherkin
Scenario: GH39-AC22 Isolate refused links by splitting
  Given the server refuses a batch with InvalidSaveRequest
  When the importer resends both halves recursively
  Then it isolates every refused link without reading a link number from the message
  And it counts each failure under refused and stores every other link
```

Proof: integration test with a sink that refuses one link.

```gherkin
Scenario: GH39-AC23 Reject a mismatched response
  Given a response has a different number of outcomes than links sent
  When the importer reads the response
  Then it exits with code 3 and leaves the checkpoint unchanged
```

Proof: unit test.

### Link quota (#40)

```gherkin
Scenario: GH39-AC24 Stop immediately at the account limit
  Given the server refuses a batch that would exceed quota
  When the importer identifies the error by type instead of message text
  Then it stops without retrying or splitting and keeps the checkpoint at the last complete page
  And it exits with code 3 and --json gives code link_quota_exceeded
  And the message gives the limit and this run's stored count including the partial page
  And it explains that the same command resumes after the limit increases
```

Proof: unit test with a sink that throws the #40 error; local E2E against
a server with a limit of 150.

```gherkin
Scenario: GH39-AC25 Resume after a quota increase
  Given a quota stop left a checkpoint and the account now has a higher limit
  When I repeat the same command
  Then it resumes at the checkpoint and finishes with each link stored once
```

Proof: local E2E, which starts the server again with a higher limit.

### Checkpoint and resume

```gherkin
Scenario: GH39-AC26 Write a private checkpoint after each page
  Given a real import has sent a page
  When the server accepts all its batches
  Then the importer writes a temporary file with mode 0600
  And it renames the file to <profile data folder>/import/goodlinks.json
  And the checkpoint records the schema number, server URL and token mark
  And it records the last addedAt and GoodLinks IDs at that second
  And it also holds counts and the start, update and end times
  And it holds nothing else, including no link URL, title, tag or token
```

See [What the build changed](#what-the-build-changed) for the token mark.

Proof: unit test that reads the file after a run with synthetic links and
searches it for each URL, title, and tag.

```gherkin
Scenario: GH39-AC27 Resume the next page
  Given the import stopped after page 3 of 8
  When I run the same command
  Then the first request starts at the checkpoint's addedAt minus 1 second
  And the importer drops IDs from the checkpoint and continues its counts
  And each link appears once on the server at the end
```

Proof: integration test that fails the sink in
page 4 and then runs again.

```gherkin
Scenario: GH39-AC28 Replay a partially sent page
  Given the process stopped between two batches in one page
  When I run the command again
  Then it rereads the page and the server returns created: false for existing links
  And the sum of "new" across both runs equals the number of distinct links
```

Proof: integration test.

```gherkin
Scenario: GH39-AC29 Replay a partially read second
  Given the import stops inside a same-second read
  When I restart it
  Then the checkpoint still precedes that second and the importer rereads the full second
```

Proof: unit test.

```gherkin
Scenario: GH39-AC30 Protect incompatible checkpoints
  Given the checkpoint belongs to another server or token
  When I run the import
  Then the command stops with code 1 and names --restart

Scenario: GH39-AC30 Reject an unknown schema
  Given the checkpoint has an unknown schema number
  When I run the import
  Then it stops with code 1

Scenario: GH39-AC30 Start again on request
  Given a checkpoint exists
  When I run the import with --restart
  Then it deletes the checkpoint and reads from the first link
```

Proof: unit test.

```gherkin
Scenario: GH39-AC31 Check for additions after completion
  Given a completed import left a checkpoint
  When I run the same command with no option
  Then counts start at 0 and the importer reads only links at or after the last addedAt
  And it reports 0 new links if GoodLinks has none

Scenario: GH39-AC31 Reread an unchanged library
  Given the full import finished and the library is unchanged
  When I run with --restart
  Then it reads the entire library and reports 0 new links
```

Proof: integration test for both.

```gherkin
Scenario: GH39-AC32 Lock one import per profile
  Given one atode import goodlinks is running
  When another import starts for the same profile
  Then the second exits with code 1 and reports the running import
  And the operating system releases import/goodlinks.lock when the old process dies
```

Proof: unit test with a second process.

```gherkin
Scenario: GH39-AC33 Stop cleanly on interrupt
  Given the importer is running
  When I press Ctrl-C (SIGINT)
  Then the importer starts no new request and keeps the last written checkpoint
  And it prints the summary so far and exits with code 130
```

Proof: integration test that sends the signal to the process.

### Dry run

```gherkin
Scenario: GH39-AC34 Preview without writing
  Given I choose --dry-run
  When the import runs
  Then it reads and maps the full library without any write call to the server
```

Proof: unit test with a sink that fails on any call.

```gherkin
Scenario: GH39-AC35 Report preview counts
  Given I chose --dry-run
  When the importer prints the summary
  Then it labels the dry run and shows links read, links to send, skips by reason and suspect dates
  And it counts links whose normalized URL already appears in the library
  And after a resume it explains that this duplicate count covers only the latest run
  And it omits "new" and "already stored"
```

Proof: unit test with golden output.

```gherkin
Scenario: GH39-AC36 Keep preview progress separate
  Given I start a run with --dry-run
  When the importer records progress
  Then a stopped run resumes from import/goodlinks.dry-run.json without changing the real checkpoint
  And a finished run deletes the preview checkpoint
  And it writes counts without link data to import/goodlinks.dry-run-result.json for GH39-AC46
```

Proof: unit test.

### Output and privacy

```gherkin
Scenario: GH39-AC37 Summarize a real import
  Given the importer writes to the server
  When it finishes
  Then the summary reports read, new, already stored, skipped and suspect dates
  And it groups skips by not-http, invalid and refused
  And read = new + already stored + skipped
  And --json returns one document with schema: atode.cli.v1

Scenario: GH39-AC37 Report checkpoint counts on error
  Given a real import stops before the end
  When the importer reports progress so far
  Then the same summary uses checkpoint counts
  And with --json it appears in the summary field of the error document on standard error
```

Proof: unit test with golden output and a schema check.

```gherkin
Scenario: GH39-AC38 Separate progress from results
  Given the importer is running
  When it reports progress
  Then before the first write one line shows the server and profile
  And each page adds one standard error line with pages read, links read, addedAt and links sent
  And --json and --quiet suppress progress
```

Proof: unit test.

```gherkin
Scenario: GH39-AC46 Confirm the write target
  Given a real import runs without --yes
  When the command prepares the first goodlinks request
  Then it first shows the server and profile
  And it shows the send count from the last completed dry run for that server and token
  And it reports if no such dry run exists and waits for one line
  And only "yes" starts the import
  And any other answer or no input exits with code 1 without sending links

Scenario: GH39-AC46 Handle non-interactive modes
  Given I run an import in JSON or preview mode
  When the importer checks confirmation
  Then a real --json import requires --yes
  And a dry run asks nothing
```

Proof: unit test; local E2E.

```gherkin
Scenario: GH39-AC39 Keep link data private
  Given an import succeeds or fails
  When the importer writes output or leaves files on disk
  Then standard output and standard error contain no link URL, title, tag, summary or token
  And the same restriction applies to --json, errors and retained files
  And only --show-skipped shows skipped links and then only by GoodLinks id
```

Proof: integration test that runs the import with synthetic links that hold
marker strings, forces each failure path, and then searches the captured
output and every file under a temporary `HOME` for the markers and the
token.

```gherkin
Scenario: GH39-AC40 Bound memory and clean up
  Given the importer processes a library
  When it completes, fails or receives a signal
  Then no temporary file remains
  And memory holds at most one page, one second of IDs and one 64-bit hash per normalized URL
```

Proof: unit test of the files left; code
review for the memory rule.

```gherkin
Scenario: GH39-AC41 Require a signed-in profile
  Given the profile has no token
  When I start the import
  Then it exits with code 2 before starting goodlinks
  And the message names atode login and atode login --token
```

Proof: unit test.

### End to end

```gherkin
Scenario: GH39-AC42 Import synthetic links end to end
  Given the local stack has a fake with 1,000 synthetic links including 300 in one second
  And the data includes 5 non-http URLs, 10 read links, 10 starred links and 20 tagged links
  When the E2E runs atode login --token and then atode import goodlinks
  Then link.list returns 995 links with the correct saved times, read times, favorites and tags
  And a second run reports 0 new links
```

Proof: local E2E (`mise run e2e`).

```gherkin
Scenario: GH39-AC43 Import a large library within the memory limit
  Given a synthetic library has 150,000 links including 2,100 in one second
  When I run the import with a counting sink
  Then it finishes and sends each link once
  And it adds less than 300 MB to the process already holding the test runner and synthetic library
```

Proof: integration test with the tag `slow`, run
before the release and not in each `verify`.

```gherkin
Scenario: GH39-AC44 Preview the owner's library
  Given the owner authorized a preview
  When the owner runs atode import goodlinks --dry-run on the real library
  Then it reads at least 148,120 links
```

Proof: manual. Evidence holds the summary counts
only.

```gherkin
Scenario: GH39-AC45 Import the owner's library once
  Given the owner separately authorized the production import
  When the owner runs the real import against production
  Then it finishes and a second run reports 0 new links
```

Proof: manual. Evidence holds the two summaries, the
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

Defaults: page size 1,000, batch size 100, 10 retries, 15 s pause. The
note of 2026-12-08 measured that a 1,000-link page timed out. A read of
the owner's library on 2026-12-15 (GH-41) found the opposite, and a
defect at 250: GoodLinks gives links with one time in an order that is
not stable, so an `--offset` inside such a second can miss links. Pages
of 250 missed 945 of 142,025 links. Pages of 1,000 missed none, and the
whole read took 137 s.

GoodLinks also shows whole seconds but compares the full time, with its
fraction, in `--added-after` and `--added-before`. So a request after
`T minus 1 s` also gives links shown at that earlier second, and a
request after `T` gives the links of `T` again. The pager skips links
that it gave before, and goes on with `--offset` until a page reaches
past `T`.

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
changing ([GH-53](gh-53-client-sign-in.md): passkeys on our own server;
the owner rejected WorkOS AuthKit on 2026-12-10). Any sign-in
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
5. **The client sign-in work** (GH-53): no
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
