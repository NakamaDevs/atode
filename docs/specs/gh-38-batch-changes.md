# GH-38 spec: batch client changes, and back off from the proxy limit

Issue: [#38](https://github.com/NakamaDevs/atode/issues/38).
Releases: the next `chrome-extension-v` release, and the next `server-v`
release only if the server changes (see Decisions). Milestone: Server v1.

Status: draft for the owner. Code follows after the owner answers the open
questions. Order: after #7 (M11) lands, and before #17.

## Goal

A client sends its changes to the server in a few large calls, not one call
for each link. A first sync of 500 links takes about 5 POSTs. When the
exe.dev proxy answers its own `429`, the client waits, keeps its queue, and
tries again later; the user loses no change and sees "Sync waits: too many
requests" instead of an error. We know whether the proxy limit covers
successful, authenticated POSTs, and `docs/deployment.md` records the
number.

## What exists today

Read on main on 2026-12-08. Much of the batching in the owner's direction is
already there:

- **Server.** `link.save(links)` takes at most 100 links
  (`LinkEndpoint.maxSaveBatch`). `link.update(states)` takes at most 100
  link states (`maxUpdateBatch`, M11) and returns the merged state of each.
  A state can be a new link, an edit, or a tombstone, and the server inserts
  a state whose link it does not have (`PostgresLinkStore.mergeAll`).
  Serverpod refuses a request over 512 KiB (`maxRequestSize: 524288` in
  `config/production.yaml`).
- **Client.** `ServerpodSyncBackend.push` and `pushStates` cut the queue
  into calls of at most 100 items and 256 KiB of encoded items. So a first
  sync of 500 links is already 5 `save` calls.
- **Idempotency.** Each item is keyed by its normalized URL, not by a
  change id. A repeated `save` of a stored link answers `created: false`
  and changes nothing. A repeated state merges to the same result, because
  M11 merges each field by its change time. A retried batch makes no
  duplicates.
- **Queue.** The extension keeps `pending` links and `changes` in
  `chrome.storage.local` until a sync succeeds. `requestSync` joins a sync
  that runs already.
- **Gaps.** The extension has no backoff: a `429` fails the sync, and the
  next save or alarm retries at once. A single save starts a sync at once,
  with no debounce. No client knows the proxy limit.

## Research

- **The proxy limit** (`docs/deployment.md`, "Proxy facts", measured
  2026-12-08): after a first burst of 10 to 30 POSTs, about 1 POST each
  second passes for each source address. The proxy's own `429` has no
  `Retry-After`, the body `Too Many Requests`, and never reaches the
  server. The exe.dev docs document no rate limit
  ([proxy](https://exe.dev/docs/proxy)).
- **What a client sees.** `serverpod_client` 3.4.13 turns a non-JSON error
  body into `ServerpodClientException('Unknown error, data: …', statusCode)`
  (`serverpod_client_shared_private.dart`). The exception has only
  `message` and `statusCode`, so no Serverpod client can read
  `Retry-After`, from the proxy or from the M9 guard.
- **Timers in a Manifest V3 worker.** Chrome stops an extension service
  worker "after 30 seconds of inactivity"
  ([service worker lifecycle](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle)),
  so a retry later than that needs `chrome.alarms`. The same page says that
  since Chrome 120 "alarms can now be set to a minimum period of 30s". The
  [chrome.alarms reference](https://developer.chrome.com/docs/extensions/reference/api/alarms)
  states only a floor of 1 second.
- **Backoff with jitter.** "Full jitter" picks a random wait between 0 and
  the capped exponential value, which spreads retries best
  ([AWS Architecture Blog, "Exponential Backoff And Jitter"](https://aws.amazon.com/blogs/architecture/exponential-backoff-and-jitter/)).

## Scope and non-goals

In scope:

- A probe that measures the proxy limit with real, successful POSTs, and
  the number in `docs/deployment.md`.
- Backoff in the shared sync code on a `429`, with the queue kept, and an
  alarm for a retry later than 30 seconds.
- A debounce of 2 seconds before a sync that a single save starts.
- Tests that a first sync of 500 links makes at most 5 `save` calls, and
  that 250 changes make at most 3 `update` calls.
- A contract note in `docs/` that later clients (#17 mobile, #28, #29,
  #30, #34, and the GoodLinks import #32) use `save` and `update` as the
  batch calls.

Non-goals:

- A new combined endpoint. See open question 1.
- Change ids for each item. The normalized URL already makes each item
  idempotent.
- Changes to the M9 limits. See Decisions.
- The mobile, desktop, CLI, and Alfred clients themselves.

## Decisions

1. **The batch calls stay `link.save` and `link.update`.** They already
   carry up to 100 items each, they are idempotent, and the extension uses
   them. A sync with saves, edits, and deletes is at most one `save` call
   and one `update` call for each 100 items, plus the pulls. Open question
   1 asks whether the owner still wants one combined call.
2. **M9 counts calls, not items.** The token limit is 300 calls in 60
   seconds, and each call holds at most 100 items, so one token can send at
   most 30,000 items a minute. The batch caps bound the work of a call, so
   counting items adds code and protects nothing more. The proxy, at about
   1 POST each second, is the tighter limit anyway.
3. **Every `429` gets the same backoff.** The client cannot read
   `Retry-After`, so it treats a proxy `429` and an M9 `429` the same:
   wait a random time between 0 and `min(5 min, 2 s × 2^attempt)`, keep
   the queue, and reset the attempt count after a sync succeeds. A wait
   over 25 seconds uses an alarm. The status shows "Sync waits: too many
   requests" with the time of the next try.
4. **Pace a long push.** After the first 10 POSTs of one sync, the client
   waits 1 second between POSTs. A first sync of 5,000 links then takes
   about 1 minute and stays under the measured proxy rate.
5. **The probe runs from the Mac, with a test account.** `mise run
   probe:proxy-post` makes a test account (`atode-proxy-probe`), a client,
   and a random token, and stores only the token's hash, with psql over
   ssh, as the GH-40 limit check does. It sends 50 `save` calls of one link
   each, one right after the other, records the status of each, and keeps
   the headers of the first `429`. Then it deletes the account and its
   links. The proxy counts POSTs for each source address, so a test account
   measures the same limit, and the owner's account and links stay as they
   are. The output holds no token and no IP address.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Measurement

**GH38-AC1.** Given the probe and a fake `curl` that answers 200 for the
first 20 POSTs and 429 after, when it runs, then it prints the status
counts, the time of the first 429, the passing rate after it, the
`Retry-After` and `Access-Control-Allow-Origin` headers of the first 429,
and whether its body is the proxy's or the M9 guard's. It deletes the test
account and every link it saved, also after a failure, and no output or
evidence file holds the token. Proof: `scripts/test_proxy_post_probe.py`.

**GH38-AC2.** Given the deployed server, when `mise run
probe:proxy-post` runs from the Mac, then `evidence/` holds its redacted output, and
`docs/deployment.md` states whether the proxy limit covers successful,
authenticated POSTs, with the measured rate. It also records the headers of
the proxy's own `429`, with an `Origin` header in the request, so we know
whether the extension can read that status (see Risks). Proof: deployed run
by the owner, and a review of the doc change.

### Batching

**GH38-AC3.** Given 500 pending links and an empty server, when the shared
sync runs, then it makes at most 5 calls, and each call holds at most 100
links and at most 256 KiB. Since M11 the extension sends new links as
states in `update` calls; `save` cuts its batches the same way (M4-AC15).
Proof: unit test of `LinkSyncer` through `ServerpodSyncBackend` and a
counting endpoint. (Existing behavior: this test locks it in.)

**GH38-AC4.** Given 250 pending changes, including deletes, when the sync
runs, then it makes at most 3 `update` calls. Proof: unit test.

**GH38-AC5.** Given a batch that the server applied but whose answer was
lost, when the client sends the same batch again, then the server holds the
same rows as after one call, and no link is saved twice. Proof: server
integration test for `save` and for `update`.

**GH38-AC6.** Given 101 links in one `save` call, or 101 states in one
`update` call, then the server refuses the call with the limit in the
message. Given a request over 512 KiB, then the server refuses it, and the
client never builds one. Proof: server integration tests and a client unit
test.

### Backoff

**GH38-AC7.** Given a backend that throws `ServerpodClientException` with
`statusCode` 429, when a sync runs, then the sync stops, every pending link
and change stays queued, and the status reads "Sync waits: too many
requests" with the next try time. Proof: unit test of `LinkSyncer`.

**GH38-AC8.** Given 429 answers in a row, when the syncer plans retries,
then attempt n waits a random time from 0 to `min(300 s, 2 s × 2^n)`, a
success resets n, and a wait over 25 seconds sets a `chrome.alarms` alarm
instead of a timer. Proof: unit test with a seeded random source and a fake
clock.

**GH38-AC9.** Given one sync that sends more than 10 POSTs, then it waits 1
second between each POST after the tenth. Proof: unit test with a fake
clock.

**GH38-AC10.** Given three saves within 2 seconds, then the extension makes
one sync, not three. Each save or popup change starts the 2 seconds again,
up to 10 seconds after the first one, so a long series of saves still syncs.
Opening the popup, "Sync now", saving the settings, and the worker start
sync at once, and that sync covers the waiting saves. Proof: unit test with
a fake timer and clock, and the M5 E2E checks pass unchanged.

**GH38-AC11.** Given a local test proxy in front of the local server that
answers each POST with `429`, no `Retry-After`, and the body `Too Many
Requests`, when the extension saves a page, then the sync plans a retry and
keeps the link, and the popup shows "Sync waits: too many requests. Next try
at HH:MM.". When the proxy lets calls through again, the planned retry sends
the link with no other event. Proof: local E2E in Chrome,
`e2e/scenarios/gh38_backoff_test.dart`. Its `429` allows any origin, as the
M9 guard's does; see Risks. The E2E covers a retry by timer, not by alarm.

### Refused batches

The owner chose option b of question 4 on 2026-12-09: the client finds and
drops a state that the server refuses, and the rest of the queue syncs.

**GH38-AC12.** Given pending changes where the server refuses one state
with `InvalidUpdateRequest`, when the sync runs, then the client sends the
queue in chunks of at most 100 states. When the server refuses a chunk, the
client sends each half again, until it finds the one state that the server
refuses. The server stores every other state, the refused change leaves the
queue, the local link stays as it is, and the run ends with no error. A
chunk of 100 with one refused state costs at most 14 more calls, or more
when `pushStates` also cuts a call at 256 KiB. Proof:
unit test of `LinkSyncer` through `ServerpodSyncBackend` and a counting
endpoint that refuses one URL.

**GH38-AC13.** Given a sync that dropped refused changes, when the popup
opens, then the status says "Synced at HH:MM. 1 link could not sync." (or
"N links could not sync."). A link leaves the count when the user
changes, deletes, or saves it again, which queues it again; when the
server sends a state of it, which the extension then takes; or when the
server address changes. A refused delete is counted too, and the link
stays deleted in the extension. A change made while the push runs stays
queued and is not counted. Proof: unit tests of `LinkSyncer` and
`PopupController`.

**GH38-AC14.** Given a split of a refused chunk, when a call of the split
fails with a `429` or another error, then the client drops no change: it
keeps the whole queue and backs off or shows the error, as GH38-AC7 says.
Proof: unit test.

## End outputs

- `scripts/proxy-post-probe.sh` with its unit test, and the
  `probe:proxy-post` mise task.
- The backoff, pacing, and debounce in the shared sync code (today in
  `apps/chrome_extension/lib/src`; in the #17 package once it exists).
- `docs/deployment.md`: the measured limit. `docs/sync-protocol.md`: the
  batch contract for every client.
- A `chrome-extension-v` release with changelog lines and evidence:
  `evidence/<tag>/NOTES.md`, the probe output, and the E2E output.

## Validation plan

Tests that fail first: GH38-AC1 (probe script), AC7 to AC10 (syncer unit
tests), and AC11 (the E2E with a 429 test proxy). AC3, AC4, AC5, and AC6
lock in what exists, so they may pass at once; each must fail when its
limit is broken by hand.

The full proof is GH38-AC11 in Chrome plus the probe run against
production.

Not automatic: the probe needs ssh to the VM, which needs the 1Password SSH
agent. The E2E uses a local proxy, so it proves the
client's answer to a `429`, not the exe.dev proxy's real rate.

## Security

- The probe makes its token on the Mac, keeps it in a file of mode 600 in a
  temporary directory, sends only its hash to the VM, and never prints it.
  It checks that no evidence file holds the token. Nobody can sign in to
  the test account: it has no GitHub user.
- The probe deletes its links. Its URLs use `https://atode-probe.example/`,
  so a leftover is easy to find.
- Backoff caps the wait at 5 minutes, so a client never stops syncing for
  good.

## Dependencies and order

- After #7 (M11): it adds `update` and the change queue this spec relies
  on. #7 is open now.
- Before #17: the shared package moves the code with backoff included.
- #32 and #34 (GoodLinks import): they use `save` in batches of 100, with
  the same backoff.

## Risks

- **The proxy limit covers successful POSTs.** Then a first sync of 5,000
  links takes about a minute with pacing. That is acceptable for one person.
  If the probe shows a lower rate, Decision 4 changes its numbers.
- **exe.dev changes the limit without notice.** Backoff still holds the
  queue, so the cost is time, not data.
- **The proxy's `429` may not allow the extension's origin.** Chrome shows
  a cross-origin status to the extension only with
  `Access-Control-Allow-Origin`. The M9 guard's `429` has it, because
  Serverpod's header middleware wraps all user middleware. Nobody has
  measured the headers of the exe.dev proxy's own `429`. Without the
  header, the extension sees a network error: it keeps the queue and shows
  "Sync failed: could not reach the server.", but it does not back off. The
  probe (GH38-AC2) records the headers of the proxy's `429`.
- **A dropped change does not reach the server.** After GH38-AC12 the
  link stays only on this computer until the user changes it again. The
  popup count (GH38-AC13) says so, so the loss is not silent.
- **A refused delete leaves the link on the server.** The deleted link is
  gone from the extension, so the user cannot change it to try again. A
  later pull that holds the link brings it back, and then it leaves the
  count. Until then the count stays. A save of the same URL also clears
  it.

## Open questions for the owner

The owner answered every question on 2026-12-09 ("all recommended"; see
the #38 comment of that day): 1a, 2 calls, 3 the owner runs the probe once
with the next deploy, and 4b (GH38-AC12 to AC14). The agent run of
2026-12-09 stays as evidence; the owner's run adds to it. The text below
stays as the record.

1. **Do you still want one combined call?** You asked for one call that
   carries saves, edits, and deletes. `link.update` can already carry all
   three as states, and `link.save` carries new links.
   - a. Keep `save` and `update` as they are. Clients send at most two
     kinds of call for each 100 items.
   - b. Add `link.push(changes)` that takes both kinds in one list, and
     keep the old calls for older extensions.
   - **Recommendation: a.** It already meets "a first sync of 500 links is
     about 5 POSTs", and it adds no endpoint to keep in step.
2. **Count M9 by calls or by items?** Recommendation: calls, for the reason
   in Decision 2.
3. **Who runs the probe against production?** Answered by the design
   change on 2026-12-09: the probe now uses its own test account, not your
   account, so an agent runs it from the Mac and adds the result to the
   docs. Say so if you want to run it yourself instead.
4. **What happens to a batch with one invalid state?** Today `link.update`
   checks every state first and refuses the whole call with
   `InvalidUpdateRequest` when one state is invalid (M11-AC8): for example
   a link that a newer `atode_core` rejects, or a clock before `savedAt`.
   The extension then keeps every change and sends the same batch on each
   sync, so one bad link blocks every later change for good.
   - a. The server answers each item: a new `update` variant returns the
     merged state or an error for each state, and stores the valid ones.
     The old `update` stays for older extensions.
   - b. The client splits a refused batch: on `InvalidUpdateRequest` it
     sends each half again until it finds the bad state, drops that change
     from the queue, keeps the local link, and shows "1 link could not
     sync". No server change. A bad batch of 100 costs at most 14 more
     POSTs, only when it happens (each split sends both halves).
   - c. Keep it as it is.
   - **Recommendation: b.** It removes the block with no new endpoint, in
     line with the recommendation for question 1, and the extra POSTs come
     only with a rare error.
