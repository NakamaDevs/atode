# GH-111 spec: a save never clears a stored link

Issue: [#111](https://github.com/NakamaDevs/atode/issues/111).
Releases: the next `server-v` release corrects the stored data of every
client. The clients get the same rule with their next release.

## Problem

A client with no answer from the server keeps a new save and sends it later.
The state of a new save has empty fields, and each clock is its `savedAt`.
The client does not know that the server already has the link.

The merge gives each field to the later clock. So the empty fields of the
later save win. The link loses its tags, read time, archive time, favorite,
and `customAttributes`. No person asked for this.

These clients send a new save as a state, with `link.update`:

| Client | Code |
|---|---|
| Chrome extension | `Outbox` and `LinkService` in `apps/chrome_extension` |
| Mobile app | `LinkSyncer` in `packages/atode_local` |
| CLI, local MCP server, desktop app | `LinkSync` in `packages/atode_cli` |

The server and all these clients use one rule, `mergeLinkStates` in
`packages/atode_sync`.

## Decisions

1. **An empty field that never changed is not a change.** A field is *unset*
   when its clock is the `savedAt` of its own state and its value is empty:
   no read time, no archive time, no tags, no favorite, or no
   `customAttributes`. In a merge, an unset field always loses to a field
   that is set.
2. **Two unset fields stay unset.** The merged clock is the merged
   `savedAt`, which is the earlier one. With the later clock, the field
   would look like a field that a person cleared.
3. **A real change still wins.** A person who removes the tags gives the
   field a clock after `savedAt`. That field is set, also when it is empty,
   and the later clock wins as before (M11-AC1).
4. **The fix is in the shared merge, not in the outbox.** The issue proposed
   `link.save` for the outbox. That corrects only the extension, and only
   after an update of each browser. The server merges the states of every
   client, so one server release also corrects the clients that are
   installed now. The outbox still calls `link.update` (GH77-AC39).
5. **No wire, storage, or migration change.** The rule reads only the
   fields that a state has today.

## Limits

- A person can save a link offline, and then change a field of that local
  copy before the sync. That change is a real change. For example, new tags
  replace the stored tags, as in M11.
- A link that already lost its fields does not get them back.
- A client that changed a link before a delete, and syncs after a new save
  of that link, can bring the old value back. The server cannot tell this
  from the case of this issue. It keeps data and does not remove it.

## Acceptance criteria

```gherkin
Scenario: GH111-AC1 A later save keeps the fields of the stored link
  Given a stored link with tags, a read time, an archive time, a favorite, and customAttributes
  When it merges with the state of a later save of the same URL, in either order
  Then the stored link does not change, and each clock stays
```

```gherkin
Scenario: GH111-AC2 A later change that clears a field still wins
  Given a stored link with each field set
  When it merges with a state that cleared each field at a later time
  Then each field is empty and has the later clock
```

```gherkin
Scenario: GH111-AC3 Two saves stay a new link
  Given two states of two saves of one URL, with no change
  When they merge
  Then the result is the state of the earlier save
```

```gherkin
Scenario: GH111-AC4 The merge order does not matter for live states
  Given live states of different saves of one URL, some with changes
  When they merge in any order
  Then the result is the same
```

Proof of AC1 to AC4: unit tests, on the VM and in Chrome.

```gherkin
Scenario: GH111-AC5 The server keeps the link
  Given the server has a link with each field set
  When a client sends the state of a later save with link.update
  Then the row does not change and keeps its changeSeq
```

Proof: integration test with Postgres.

```gherkin
Scenario: GH111-AC6 The sync of each client keeps the link
  Given a server that has a link with each field set
  And a client that saved the same URL with no server
  When the client sends its queue
  Then the server and the local copy have the fields of the stored link
```

Proof: unit tests of the extension, `LinkSyncer`, and `LinkSync`.

```gherkin
Scenario: GH111-AC7 A real offline save keeps the link
  Given a real server with a link that has each field set
  When the server stops, a person saves the page again, and the server starts
  Then the queue is empty, and the link on the server has each field
```

Proof: `e2e/scenarios/gh111_offline_save_test.dart`, with the extension in
Chrome and with the compiled CLI.
