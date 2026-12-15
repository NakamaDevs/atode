# GH-82 spec: merge the atode namespace by highlight

Issue: [#82](https://github.com/NakamaDevs/atode/issues/82).
The namespace: [GH-73](gh-73-desktop-reader.md), step 4.
`customAttributes`: [GH-41](gh-41-goodlinks-full-data.md).
Status: spec.

## Goal

Two devices can change the note and the highlights of one link before
they sync. After both sync, each device has the work of both. Today the
later `putAttributes` call replaces the whole `atode` namespace, and the
work of the other device is lost (GH-73 risks).

## Design

1. **The rule lives in `atode_core`.** The server and every client use
   `atode_core`, so each app that writes the namespace gets the same
   merge. The writes of the reader (`withNote`, `withHighlight`,
   `withHighlightNote`, `withoutHighlight`) move there from the desktop
   app, because the merge needs the times that they write.

2. **Each part has its own time.** The namespace gets these fields:

   ```json
   {
     "atode": {
       "note": "Read again.",
       "noteChangedAt": "2026-12-15T10:00:00.000Z",
       "highlights": [
         {
           "id": "h3f9c2a1b7d4e6085",
           "content": "A change goes to the local copy first.",
           "note": "The rule of the desktop app.",
           "createdAt": "2026-12-15T09:30:00.000Z",
           "updatedAt": "2026-12-15T09:40:00.000Z"
         },
         {"id": "h00aa11bb22cc33dd", "deletedAt": "2026-12-15T09:50:00.000Z"}
       ]
     }
   }
   ```

   - `noteChangedAt` is the time of the last note write. An empty note
     removes `note` and keeps `noteChangedAt`, so the removal can win.
   - A highlight write sets `updatedAt`. A new highlight has
     `createdAt` only.
   - A delete keeps a **tombstone**: the `id` and `deletedAt` only. The
     reader shows no tombstone.
   - All times are UTC ISO 8601 text from the clock of the device.

3. **The merge.** `mergeAtodeAttributes(a, b)` gives one value from two.
   The result is the same in both orders, and a merge with itself gives
   the same value.
   - The note: the later `noteChangedAt` wins, with its `note` or its
     removal. A missing time is older than any time. On equal times, the
     longer note wins, then the larger by code unit.
   - The highlights: a union by `id`. For one `id`, the later version
     wins. The version time is `deletedAt`, else `updatedAt`, else
     `createdAt`. On equal times, a tombstone wins, then the larger
     canonical JSON. An item with no `id` is dropped.
   - The order: live highlights by `createdAt`, then by `id`. The
     tombstones come after them, by `id`.
   - `source` and `importedAt` are left out. The server adds them again.
   - Another key that the app does not know: the larger canonical JSON
     wins, so a newer app does not lose a field.

4. **Tombstones end.** A write drops each tombstone whose `deletedAt` is
   more than 90 days before the clock of the device, and it keeps at
   most the 200 newest tombstones. A device that is offline for more
   than 90 days can then bring a deleted highlight back. That is the
   price of a namespace that stays under the 64 KiB limit (GH41-AC2).

5. **Where the sync merges.** The client merges. The server does not
   change: `putAttributes` still replaces the namespace.
   - A sync run now pulls **before** it sends the queue: the push of the
     link states, then the pull, then `putAttributes`. (GH-73 step 4 sent
     the queue first.)
   - When a pulled state or a push answer has a link with a queued
     value, the app merges the server value with the queued value. The
     local link and the queue both get the result. So the next
     `putAttributes` call carries the work of both devices.
   - A link with no queued value takes the server value, as before.

6. **The window that stays.** Between the pull and `putAttributes` of
   one device, the call of another device can still be lost. The window
   is one sync run, not the time offline. To close it, the server must
   merge in the same transaction. That is a server change and a deploy,
   so it is not part of this issue. GH-83
   ([spec](gh-83-server-atode-merge.md)) merges on the server.

7. **Old clients.** Desktop 0.8.0 and 0.9.0 write no times and delete a
   highlight by removing it. Their writes still merge: an item with no
   time is older than any item with a time. A highlight that an old
   client removed can come back when a new client merges it from its
   queue. Old clients keep the tombstones that they read, because their
   writes keep the items that they do not show.

## Acceptance criteria

### atode_core

```gherkin
Scenario: GH82-AC1 The writes set the times and keep tombstones
  Given an atode value
  When withNote, withHighlight, withHighlightNote, and withoutHighlight run with a time
  Then the note write sets noteChangedAt, and an empty note keeps it with no note
  And a new highlight has createdAt, and a note on it sets updatedAt
  And a delete leaves a tombstone with the id and deletedAt only
```

```gherkin
Scenario: GH82-AC2 The later note wins, with its removal
  Given two values with notes at different times
  When mergeAtodeAttributes merges them in both orders
  Then the note of the later noteChangedAt wins
  And a later removal wins over an earlier note
  And on equal times the longer note wins, then the larger
```

```gherkin
Scenario: GH82-AC3 Highlights merge by id
  Given two values with highlights made on two devices
  When mergeAtodeAttributes merges them in both orders
  Then the result has the highlights of both, live by createdAt and id, then the tombstones
  And for one id the later version wins, and on equal times the tombstone wins
  And an item with no id is dropped
```

```gherkin
Scenario: GH82-AC4 The merge is stable
  Given any two values from the tests
  When mergeAtodeAttributes merges a with b, b with a, and a with a
  Then a with b equals b with a
  And a with a equals a without source and importedAt
  And merging the result with a or b again changes nothing
```

```gherkin
Scenario: GH82-AC5 Old tombstones end
  Given a value with tombstones of 100 days and of 10 days, and 250 recent tombstones
  When a write runs
  Then the tombstone of 100 days is gone
  And at most the 200 newest tombstones stay
```

### atode_cli sync

```gherkin
Scenario: GH82-AC6 A sync run pulls before it sends the queue
  Given a queued atode value
  When a sync run starts
  Then it pushes the link states, then pulls, then calls putAttributes
```

```gherkin
Scenario: GH82-AC7 Two devices keep the work of both
  Given device A and device B with one link
  When A makes a highlight and a note, B makes another highlight, and both sync in turn
  Then after both sync again, each device has both highlights
  And the note of the later write is on both devices
  And a highlight that A deleted stays deleted on B
```

```gherkin
Scenario: GH82-AC8 A pulled value merges into the queue
  Given a queued atode value that is not sent yet
  When a pulled state of the link has another atode value
  Then the local link and the queue have the merge of both
  And the goodlinks namespace comes from the server
```

### Desktop app

```gherkin
Scenario: GH82-AC9 The reader writes with times and shows no tombstone
  Given the reader of a link with a highlight and a tombstone
  When the person deletes the highlight and writes a note
  Then the stored atode value has two tombstones and a noteChangedAt
  And the reader shows no highlight of the person
```

## Validation plan

- Unit tests of the merge and the writes in `packages/atode_core`
  (GH82-AC1 to AC5).
- Sync tests in `packages/atode_cli` with two devices on one fake server
  (GH82-AC6 to AC8).
- Widget tests of the reader (GH82-AC9), and `mise run desktop:check`.
- `mise run verify` in the pre-push hook.

## Risks

- The window of one sync run stays (Design 6) until a server with GH-83
  is deployed.
- A device offline for more than 90 days can bring a deleted highlight
  back (Design 4).
- The device clocks decide the order. A device with a clock far ahead
  wins each conflict until real time passes its clock.
- The change is in `atode_core`, so each component that watches it gets
  a CHANGELOG line. Only the desktop app writes the namespace now.
