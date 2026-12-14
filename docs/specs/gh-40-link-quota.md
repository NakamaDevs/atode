# GH-40 spec: a limit on the live links of each account

Issue: [#40](https://github.com/NakamaDevs/atode/issues/40).
Releases: the next `server-v` release and the next `chrome-extension-v`
release after this change lands. Check the latest tags before each bump.
Milestone: Server v1.

## Goal

One account can hold at most 250,000 live links by default. A call that
would add links past the limit stores nothing and gets an error that names
the limit. The extension keeps the unsent links, and its popup shows "the
account is full" with the limit. Deletes and edits always work, so the user can make
room. The server log shows the link count of each account, so we see growth.

## Why

The research note
[2026-12-08-goodlinks-export.md](../research/2026-12-08-goodlinks-export.md),
section 8, gives the reason. The allowlist limits who can sign in. It does
not stop a client with a bug, or a stolen token, from filling the disk. The
M9 token limit (300 calls in 60 s) with 100 links in each call still allows
1.8 million links an hour. The owner's GoodLinks library has 148,120 links,
so a default below that would block the owner's own import (#32).

## Scope and non-goals

In scope:

- The setting `ATODE_MAX_LINKS_PER_ACCOUNT` and a limit for one account in
  the database.
- The check in `link.save` and `link.update`, the two batch calls of #38.
- A typed error, `LinkQuotaExceeded`, in the server protocol and in
  `atode_client`.
- The extension: the status text, the queue, and tombstones before live
  states in a push.
- Log lines for the link count and for a refused call.
- A deployed check with a test account that has a low limit.

Non-goals:

- A limit on tombstones, on tags, or on bytes. See Risks.
- A page that shows the count against the limit in the web app (#12) or the
  admin site (#13). The admin site can later edit the limit of one account.
- Purging tombstones (M11, out of scope there too).
- A change to the M9 limits or to the #38 backoff.

## Decisions

1. **What counts.** A live link: a `link` row of the account with no
   `deletedAt`. Archived links count. Tombstones do not count.
2. **A batch is all or nothing.** The issue asks for this, and `save` and
   `update` already store nothing when one item is not valid (M4, M11-AC8).
   A result for each item would need a new result type in both calls, and
   every client would need code for a part-stored batch.
3. **The server counts the net change of a batch.** A new row with a live
   state, or a tombstone that becomes live, adds 1. A live row that becomes
   a tombstone subtracts 1. A call is refused only when it adds more than
   it removes and the count after it is above the limit. So an edit, a
   delete, and a repeated batch (#38, GH38-AC5) never fail, also when the
   account is above a limit that was lowered.
4. **The error is a new typed exception**, `LinkQuotaExceeded`, with
   `message`, `limit`, and `liveLinks`. Both calls throw the same type, so a
   client has one case. Serverpod sends it with status 400. A client built
   before this change cannot read the type: the extension 0.4.0 shows "the
   server answered with error 400" and keeps its queue.
5. **The limit of one account can differ.** `account.maxLinks` is a
   nullable column. Null means the setting. This gives the test account of
   the deployed check its low limit, and no production setting changes.
6. **No backoff on this error.** A retry cannot succeed until the user
   deletes links. The extension tries again at the next sync, as for any
   failed sync.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.
Integration tests run the real server against the real Postgres in Docker.

### Setting

```gherkin
Scenario: GH40-AC1 Configure the default quota
  Given the server reads ATODE_MAX_LINKS_PER_ACCOUNT
  When the server starts
  Then an absent setting gives 250000 and a positive whole number sets that limit
  And any other value stops startup with an error naming the variable
  And invalid values include an empty string, 0, -1, 1.5 and abc
```

Proof: unit test.

```gherkin
Scenario: GH40-AC2 Apply account overrides
  Given the migration added maxLinks as null to every account without changing other data
  When the server checks a call
  Then a set maxLinks overrides the setting and null uses the setting
```

Proof: integration test, and the migration test.

### `save`

```gherkin
Scenario: GH40-AC3 Fill the final slots
  Given an account has N - 2 live links and a limit of N
  When the client calls save with 2 new links and then with 1 more
  Then the server stores the first two links
  And the last call throws LinkQuotaExceeded with limit N and liveLinks N and stores nothing
```

Proof: integration test.

```gherkin
Scenario: GH40-AC4 Refuse a whole batch over quota
  Given an account has N - 1 live links and a limit of N
  When the client calls save with 3 new links
  Then it throws LinkQuotaExceeded and stores none of the 3
  And the count stays N - 1 and the account feed has no new position
```

Proof: integration test.

```gherkin
Scenario: GH40-AC5 Permit an idempotent retry
  Given an account is at its limit
  When a client calls save for links it already has
  Then each result has created: false and the repeated batch succeeds (GH38-AC5)
```

Proof: integration test.

```gherkin
Scenario: GH40-AC6 Refuse restoration without a free slot
  Given an account at its limit has a tombstone
  When the client calls save for that link with savedAt after deletion
  Then it throws LinkQuotaExceeded and the row stays a tombstone despite M11-AC13
```

Proof: integration test.

```gherkin
Scenario: GH40-AC7 Count live links per account
  Given one account is full and another has room
  When the second account saves a link
  Then the save succeeds and its count excludes tombstones and other accounts' links
```

Proof: integration test.

### `update`

```gherkin
Scenario: GH40-AC8 Refuse a new live state at the limit
  Given an account is full
  When a client sends update with a live state for an unknown key
  Then it throws LinkQuotaExceeded and changes nothing
```

Proof: integration test.

```gherkin
Scenario: GH40-AC9 Allow edits and deletes at the limit
  Given an account is full
  And a batch contains read, archive, tag or favorite edits to stored links
  And the batch includes tombstones for stored and unknown keys
  When the client sends the batch through update
  Then the update succeeds
```

Proof: integration test.

```gherkin
Scenario: GH40-AC10 Replace one live link in a full account
  Given an account is full
  When update contains one tombstone for a live link and one new live state in either order
  Then the call succeeds and the count stays at the limit

Scenario: GH40-AC10 Reject a net increase in a full account
  Given an account is full
  When update contains one tombstone for a live link and two new live states
  Then it throws LinkQuotaExceeded and changes nothing
  And the original link stays live
```

Proof: integration test.

```gherkin
Scenario: GH40-AC11 Permit reductions after a quota decrease
  Given the new limit is below the current live count
  When the client sends update
  Then tombstones or edits alone succeed
  And a call adding a live link throws LinkQuotaExceeded
```

Proof: integration test.

```gherkin
Scenario: GH40-AC12 Serialize simultaneous saves against the quota
  Given two save calls together would exceed one account's limit
  When both calls run concurrently
  Then one stores its links and the other throws LinkQuotaExceeded
  And the count stays at or below the limit
```

Proof: integration test.

### The error

```gherkin
Scenario: GH40-AC13 Return a typed quota error
  Given the server refuses a call over HTTP for exceeding quota
  When atode_client receives the response
  Then the status is 400 and the client catches LinkQuotaExceeded with limit and liveLinks
  And the message is "The account holds at most <limit> links. It has <liveLinks>, and this call adds <net>. Nothing was stored."
```

Proof: integration test over HTTP.

### Logs

```gherkin
Scenario: GH40-AC14 Log account counts without personal data
  Given the server counts links on startup and every 24 hours
  When a count runs
  Then one JSON line per account has event link_count, account ID, liveLinks, deleted and limit
  And the line contains no login, URL, title or token
```

Proof: integration test.

```gherkin
Scenario: GH40-AC15 Limit refusal logging
  Given the server refuses a call for exceeding quota
  When it logs the refusal
  Then one JSON line has event link_quota_refused, account, client, liveLinks, limit and method
  And further refusals for that account produce no line for 10 minutes
```

Proof: unit test with a fake clock, and integration test.

### Extension

```gherkin
Scenario: GH40-AC16 Explain the quota in the popup
  Given the backend throws LinkQuotaExceeded with limit 250000
  When the extension syncs
  Then all pending links and changes stay queued and all local links stay in place
  And the popup uses limit instead of the server's message
  And it reads "Sync failed: the account is full. The server keeps at most 250,000 links. Delete links to make room."
```

Proof: unit test of `LinkSyncer` and `describeSyncError`.

```gherkin
Scenario: GH40-AC17 Make room before adding links
  Given the queue has tombstones and live states
  When the syncer builds update calls
  Then every tombstone precedes every live state
  And a delete reaches the server before or in the same call as a link needing that space
```

Proof: unit test.

```gherkin
Scenario: GH40-AC18 Recover after deleting links
  Given sync failed with a quota error
  When I delete links in the popup and sync runs
  Then the deletes and queued links reach the server
  And the error clears
```

Proof: unit test with a fake backend that enforces a limit.

```gherkin
Scenario: GH40-AC19 Keep an extra link locally
  Given the local server sets ATODE_MAX_LINKS_PER_ACCOUNT=3
  And a fresh Chrome profile has the built extension
  When I save 4 pages
  Then the server stores 3 links and the popup lists 4
  And the popup shows "account is full" with limit 3

Scenario: GH40-AC19 Upload the waiting link after a delete
  Given the fourth link awaits a free slot on the local server
  When I delete one synced link in the popup
  Then the fourth link reaches the server
  And the server has 3 live links and the error clears
```

Proof: local E2E (`mise run e2e`).

### Deployed

```gherkin
Scenario: GH40-AC20 Exercise a temporary deployed account
  Given the server is deployed
  When I run mise run e2e:link-quota:deployed
  Then it creates a test account with maxLinks 3 and one random token for this run only
  And saving 3 links returns 200 and 1 more returns 400 with LinkQuotaExceeded and limit 3
  And one update with a tombstone and a new link returns 200
  And the test deletes the account, client, token and links
  And it prints PASS or FAIL for each step and never prints the token
```

Proof: the output in the release notes, and a script test with a fake
`ssh` and `curl`.

```gherkin
Scenario: GH40-AC21 Check quota reporting after deploy
  Given the deployment finished
  When I run mise run smoke and mise run e2e:deployed
  Then both pass and the server log has one link_count line for the owner's account
```

Proof: the outputs in the release notes.

## End outputs

- Server: the setting, the `account.maxLinks` migration, the check in
  `PostgresLinkStore`, `LinkQuotaExceeded`, and the log lines. Release tag
  `server-v<next>`.
- `atode_client`: the generated `LinkQuotaExceeded` type.
- Extension: the status text and the tombstone order. Release tag
  `chrome-extension-v<next>` with its zip.
- `scripts/link-quota-deployed.sh`, its script test, and the
  `e2e:link-quota:deployed` mise task.
- Docs: `docs/deployment.md` (the setting, the limit of one account, the
  log lines) and changelog lines for the server and the extension.
- Evidence under `evidence/<tag>/`: `NOTES.md`, the E2E output, the smoke
  output, the deployed E2E output, and the deployed quota check output.

## Validation plan

Tests that fail first:

1. GH40-AC1: unit test of the setting.
2. GH40-AC3 to AC12: integration tests of `save` and `update` with a limit
   of 5. GH40-AC2 with the migration test.
3. GH40-AC13: the HTTP test with the real client.
4. GH40-AC14 and AC15: the log tests.
5. GH40-AC16 to AC18: `LinkSyncer` unit tests.
6. GH40-AC19: the local E2E in Chrome.
7. GH40-AC20: the script test, then the deployed run.

The full proof is GH40-AC19 in Chrome and GH40-AC20 against production.

Not verified automatically:

- The default of 250,000 on production. A test with 250,000 rows is too
  slow for `verify`. The tests use small limits, and the `link_count` line
  of GH40-AC21 shows the production limit.
- The cost of the count with 150,000 links. See Risks; measure it with the
  GoodLinks import (#32).

## Design notes

**The check.** `PostgresLinkStore.saveAll` and `mergeAll` already run in one
transaction under the write lock of all accounts. Each adds up the net
change of its batch. When the net change is above 0, it counts the live
rows of the account at the end of the transaction, which includes its own
writes. When the count is above the limit, it throws, and the transaction
rolls back. Writes run one at a time, so the count is exact and two calls
cannot both pass (GH40-AC12). A call with a net change of 0 or less runs no
count.

**The limit.** The store reads `account.maxLinks` in the same transaction,
only when it must count. Null gives the setting. The server reads
`ATODE_MAX_LINKS_PER_ACCOUNT` once at start, as it reads the M9 settings.

**The error type.** `link_quota_exceeded.spy.yaml`:

```yaml
exception: LinkQuotaExceeded
fields:
  message: String
  limit: int
  liveLinks: int
```

`liveLinks` is the count before the call. The store throws a plain Dart
exception, and the endpoint maps it to the protocol type.

**The web app.** A web session only reads links (M10), so it needs no
change.

**Other clients.** #17, #28, #29, #30, #32, and #34 use `save` and `update`
through `atode_client`. Each must show `LinkQuotaExceeded` to its user and
keep its queue. The GoodLinks import (#32) must stop at the first refusal
and report how many links it stored.

**Security.**

- The limit is per account, not per token, so a second token of one account
  gets no more room.
- The error tells a client only its own count and limit.
- The log lines hold account and client ids, and no login, URL, title, or
  token.
- The deployed check makes its token from 32 random bytes, sends only the
  SHA-256 hash to the database, keeps the token in a mode-600 file in a
  temporary directory, and deletes its rows at the end, also after a
  failure. Its account has the login `atode-quota-check` and no GitHub user
  id, so nobody can sign in to it. Its links use
  `https://atode-quota.example/`.

## Dependencies and order

- **#38 (batch changes).** No endpoint changes there, so the two changes
  touch different server code. Both touch `link_syncer.dart` in the
  extension: #38 adds backoff for a `429`, and this change adds the quota
  status and the tombstone order. The quota error is not a `429`, so the
  #38 backoff must not start for it. Whichever lands second rebases.
- **#13 (admin site).** It can later show the counts and edit
  `account.maxLinks`.
- **#32 and #34 (GoodLinks import).** They need this limit first, because
  the import is the first client that sends 148,120 links.
- **#12 and #31** deploy the server in the same period. Deploys go one at a
  time, and the server version comes from the latest tag at release time.

## Risks

- **The count costs time under the write lock.** A count of 150,000 live
  rows of one account reads the (`accountId`, `changeSeq`) index or the
  table, for each call that adds links. Estimate: 10 to 30 ms. The
  GoodLinks import makes about 1,500 such calls. If the measured cost is
  too high, a later change keeps a counter on the `account` row.
- **A refused call does its writes first.** The server writes the rows of
  a batch, counts, and then rolls back. A full account whose client tries
  again at each sync costs up to 100 inserts for each try, under the write
  lock of all accounts, and leaves dead rows for vacuum. The M9 limits
  bound the rate. If the logs show many `link_quota_refused` lines, a later
  change plans the batch with reads first and refuses before it writes.
- **Tombstones are not limited.** A client can still fill the disk with
  tombstones for new keys: each call stores up to 100. The M9 limits are
  then the only bound. A limit on all rows (for example 4 times the live
  limit) is a small later change. See open question 2.
- **A full batch fails for one link.** With room for 40 links, a batch of
  100 new links stores none. That is correct by Decision 2, and the limit
  is far from the normal case. The user sees the status and deletes links.
- **An old extension shows "error 400".** The extension 0.4.0 does not know
  the new type. It keeps its queue, so no link is lost.

## Open questions for the owner

None of these blocks the build. Each has a default that the code follows
until you say otherwise.

1. **Is a test account made by SQL acceptable for the deployed check?**
   The check inserts an account, a client, and a token hash with `psql`
   over ssh, and deletes them at the end.
   - a. Yes, as GH40-AC20 describes.
   - b. No. Prove the limit only with the local E2E, and show the
     production limit with the `link_count` log line.
   - **Recommendation: a.** The issue asks for a deployed refusal in a test
     account, and the owner's limit and links stay as they are.
2. **Limit tombstones too?**
   - a. No limit now. Open an issue for a row limit.
   - b. Add a limit on all rows of an account in this change.
   - **Recommendation: a.** It keeps this change small, and the M9 limits
     slow the abuse.
3. **Is the default of 250,000 correct?** Recommendation: yes. It is the
   value of the research note, with room for the 148,120 GoodLinks links.
