# Sync protocol for Atode clients

This page is the contract for every client that syncs links with the Atode
server: the Chrome extension, and later the mobile app (#17), the desktop
app (#30), the CLI (#34), the Alfred workflow (#28), and the GoodLinks
import (#39). The specs hold the details and the tests; this page links to
them.

Today the Chrome extension follows all of it. `packages/atode_client` has
the batching and the pacing; the backoff and the debounce are in the
extension's `LinkSyncer`, and move to the shared package in #17.

## Calls

Every call is an HTTPS `POST` to the server's `link` endpoint, with the
client's API token as `Authorization: Bearer <token>` (M8).

| Call | What it does | Limit |
|---|---|---|
| `save(links)` | Stores new links. A link that is already stored comes back with `created: false`. | 100 links |
| `update(states)` | Merges link states: an edit, a delete (a tombstone), or a new link. Returns the merged state of each, in order (M11). | 100 states |
| `changes(cursor, limit)` | Returns the states that changed after `cursor`, tombstones too, in change order (M11). With `omit`, each state has its `customAttributes` without those namespaces (GH-77). | `limit` 1 to 500; `omit` at most 8 namespace names |
| `list(cursor, limit)` | Returns the live links that changed after `cursor` (M4). Older clients use it. | `limit` 1 to 500 |
| `recent(limit, cursor)` | Returns one page of the links that are not archived, newest `savedAt` first, as states with no `customAttributes` (#77). | `limit` 1 to 100 |
| `search(query, limit, cursor)` | Returns one page of `recent` with only the links whose title or URL holds each word of `query`, in any letter case (#77). | `limit` 1 to 100, `query` 200 characters |
| `find(query, limit, cursor)` | Returns one page of the live links that match a `LinkQuery`, in the order of `recent`, as states with their `customAttributes` (#97). The text words match word starts in the title, URL, tags, summary, note, highlights, and article text. The filters are the state, tags, highlights, article text, source, a saved date range, and a `customAttributes` containment. | `limit` 1 to 100, text 200 characters and 16 words, attributes 4 KiB |

`recent` and `search` are for a client that keeps no copy of the links.
The Chrome extension uses them (#77). The cursor of an answer is null when
no link follows. A state from a page has the clocks of the link, so the
client can change one field and send the state with `update`. The merge
keeps the `customAttributes` of the server: the state has an empty map
with the same clock, and on equal clocks the longer text wins.

The desktop app uses `find` (#97). Its cursor has the form of the
`recent` cursor.

`changes`, `list`, `recent`, `search`, and `find` take an optional `build`,
`<name>/<version>`. With `ATODE_MIN_CLIENT_VERSIONS` set, the server
refuses a build below the minimum of its name with `ClientUpdateRequired`.

The server refuses a request over 3 MiB (512 KiB before GH-41 step 3). A
client cuts its batches at 100 items and 256 KiB of encoded items
(`ServerpodSyncBackend.maxSaveBatch`, `maxSaveBytes`).

Article text is not in the sync feed. The `article` endpoint reads it on
demand: `read`, `readMany`, `digests`, and `put`. An article write
changes no link state. See GH-41 step 3.

## Batches

- **Send many items in one call.** Queue local changes and send them in
  `update` calls of up to 100 states. A first sync of 500 links is 5 calls,
  not 500 (GH38-AC3, GH38-AC4).
- **A retried batch is safe.** Each item is keyed by its normalized URL,
  not by a change id. A `save` of a stored link changes nothing, and a
  repeated state merges to the same result. So a client can send a batch
  again when it lost the answer (GH38-AC5).
- **Send deletes first.** Put every tombstone before every live state, so a
  delete makes room in a full account before the new links need it
  (GH40-AC17).
- **A refused call stores nothing.** The server checks the whole call
  first. A full account throws `LinkQuotaExceeded` with the limit (GH40):
  keep the queue and try again at the next sync. A call over 100 items
  throws `InvalidSaveRequest` or `InvalidUpdateRequest` with the limit in
  the message (GH38-AC6); a client that cuts its batches never sends one.
- **Find and drop a refused state.** One invalid item makes the server
  refuse its whole call with `InvalidUpdateRequest` (or
  `InvalidSaveRequest` for `save`). Send each half of the call again, until
  only the refused items are left. Drop each refused change from the
  queue, keep the local link as it is, and tell the user "1 link could not
  sync". The link leaves that count when it changes again, when the server
  sends its state, or when the server address changes. Do not drop a
  change on a `429` or any other error (GH38-AC12 to AC14). The extension
  does this for `update`; it no longer calls `save`.

## Merge rules

The server merges each field by its change time; the later change wins
(M11). A tombstone wins over changes made before the delete, and a save
after the delete brings the link back. A second save of a link that exists
clears nothing: an empty field whose clock is still `savedAt` loses to a
field that is set ([GH-111](specs/gh-111-offline-save-merge.md)). A clock more than 5 minutes after
the server's clock is set to the server's clock. See
[M11](specs/m11-sync-changes.md).

## Cursors

Keep the cursor of the last page, also when `hasMore` is false, and start
the next pull from it. Follow `hasMore` until it is false. When the server
refuses a cursor, as after a database reset, pull from the start again;
applying a state twice changes nothing (M4-AC11, M11-AC14).

## Pace and back off

The exe.dev proxy in front of the server limits POSTs for each source
address. On 2026-12-09 it passed 50 successful calls at about 2.6 each
second, but it refused unauthenticated calls at about 1 each second after a
burst (see [deployment](deployment.md#proxy-facts-for-issue-10)). The M9
limits of the server count calls for each token and each address
([M9](specs/m9-rate-limiting.md)). So every client:

1. **Waits for more changes before it syncs.** After a save or an edit,
   wait 2 s for more of them, at most 10 s from the first. A sync that the
   user asks for runs at once (GH38-AC10).
2. **Paces a long sync.** Send the first 10 calls of a sync at once, then
   wait 1 s before each later call (`CallPacer`, GH38-AC9).
3. **Backs off after a `429`.** Stop the sync, keep every unsent change,
   and wait a random time from 0 to `min(5 min, 2 s × 2^n)`, where n is the
   count of `429` answers in a row. A good sync sets n to 0, and another
   failure clears the wait. Store the time of the next try, so a restarted
   client waits too, and make no call before it (GH38-AC7, GH38-AC8).
   A Serverpod client cannot read `Retry-After`, so the proxy's `429` and
   the M9 guard's `429` get the same backoff.
4. **Tells the user.** Show "Sync waits: too many requests" and the time of
   the next try, not an error.

A browser client sees a cross-origin status only with
`Access-Control-Allow-Origin`. The M9 guard's `429` has it. The headers of
the proxy's own `429` are not known yet, so a browser client can see that
answer as a network error (GH-38 spec, Risks).
