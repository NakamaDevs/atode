# GH-83 spec: merge the atode namespace on the server

Issue: [#83](https://github.com/NakamaDevs/atode/issues/83).
The client merge: [GH-82](gh-82-atode-attributes-merge.md).
`putAttributes`: [GH-41](gh-41-goodlinks-full-data.md), GH41-AC12.
Status: spec. Not deployed.

## Goal

No write to the `atode` namespace of a link loses the work of another
device. GH-82 merges on the client, so the window is one sync run: a
write of device B between the pull and the `putAttributes` call of
device A is lost (GH-82 Design 6). The server closes that window.

## Design

1. **The server merges the `atode` namespace.** In `putAttributes`, a
   write to the namespace `atode` stores
   `mergeAtodeAttributes(stored, written)` from `atode_core`, not the
   written value. `stored` is the value on the server without `source`
   and `importedAt`. Then the server adds `source` and `importedAt`, as
   it does now (GH-41 Decision 8).
2. **No new lock.** `putAttributes` already runs in one transaction that
   holds the write lock of the `link` table (`pg_advisory_xact_lock`).
   The read of the stored value and the write are in that transaction,
   so two calls cannot interleave.
3. **The result.** When the merge gives the stored value, the result is
   `unchanged`, and the row does not change. Else the result is
   `updated`, and `attributesChangedAt` moves, as now. The answer has no
   value. The client gets the merged value with its next pull.
4. **Other namespaces do not change.** A write to `goodlinks` or to any
   other namespace still replaces it.
5. **The limits.** The merged value must pass `checkCustomAttributes`,
   with the 64 KiB limit (GH41-AC2). When the merge breaks a limit, the
   call throws `InvalidAttributesRequest` and stores nothing, as a
   written value that breaks a limit does now.
6. **No pruning on the server.** The server does not drop tombstones.
   The clients drop them when they write (GH-82 Design 4). A merge with
   no prune is the same in both orders.
7. **Old clients.** Desktop 0.8.0 and 0.9.0 delete a highlight by
   leaving it out. After this change, the server keeps such a highlight,
   and the delete does not stick. Desktop 0.10.0 and later write a
   tombstone. The fix for a user is to update the desktop app. No other
   client writes the namespace.
8. **Releases.** A server minor release. No migration. No client
   change: the client merge of GH-82 stays, and a merge of a merged
   value changes nothing. The deploy is a decision of the coordinator.

## Acceptance criteria

```gherkin
Scenario: GH83-AC1 Two writes of two devices both stay
  Given a link with no atode value on the server
  When device A writes a value with highlight a, and then device B writes a value with highlight b and no highlight a
  Then the stored atode value has highlight a and highlight b
  And it has source "atode" and an importedAt
```

```gherkin
Scenario: GH83-AC2 The later note and a tombstone win on the server
  Given a stored atode value with a note and highlight a
  When a device writes a later note and a tombstone of highlight a
  Then the stored value has the later note and the tombstone of highlight a
  And a write of an older note after that does not change the note
```

```gherkin
Scenario: GH83-AC3 A write that merges to the stored value is unchanged
  Given a stored atode value
  When a device writes a value that is older in each part
  Then the result is unchanged
  And the row and its attributesChangedAt do not change
```

```gherkin
Scenario: GH83-AC4 Other namespaces still replace
  Given a stored goodlinks value with the keys x and y
  When a device writes a goodlinks value with the key x only
  Then the stored goodlinks value has the key x only
```

```gherkin
Scenario: GH83-AC5 A merge that breaks the size limit stores nothing
  Given a stored atode value near the 64 KiB limit
  When a device writes other highlights that make the merge larger than the limit
  Then the call throws InvalidAttributesRequest
  And the stored value does not change
```

```gherkin
Scenario: GH83-AC6 Parallel writes keep the work of each
  Given a link with no atode value on the server
  When 10 clients write 10 different highlights at the same time
  Then the stored atode value has all 10 highlights
```

## Validation plan

- Integration tests in `packages/atode_server` against the local
  Postgres (`mise run server:db:up`), next to GH41-AC12
  (GH83-AC1 to AC6).
- The tests of GH41-AC12 still pass for the `goodlinks` namespace.
- `mise run verify` in the pre-push hook.
- No deploy in this issue. The coordinator decides the deploy.

## Risks

- An old desktop app (0.8.0, 0.9.0) cannot delete a highlight that the
  server has (Design 7).
- The merge reads and writes under the table write lock, as now. A
  large `atode` value costs one more parse and one merge in the lock.
  The value is at most 64 KiB.
- The device clocks decide the order, as in GH-82.
