# GH-64 spec: the smoke check deletes its link with a tombstone

Issue: [#64](https://github.com/NakamaDevs/atode/issues/64).

## Problem

`mise run smoke` saves one link with the token in `shared/api-token`. That
token belongs to the "Migrated client" of the owner's account. The link is
`https://atode-smoke.example/<time>`.

At the end, the script deleted the row with `DELETE FROM link` through
psql. A deleted row leaves no tombstone, so the change feed never tells a
client about the delete (M11). An app that synced between the save and
the delete kept the link. When the script stopped before the delete, the
link also stayed on the server.

The install check in `deploy/install-exe.sh` also uses the token. It calls
only `list` with `limit` 1, so it saves nothing.

## Decision

The smoke check keeps the token of the owner's account, and it deletes its
link through `link.update` with a tombstone. A test account was the other
option. It adds an account and a token in production for each run, and its
removal needs SQL DELETE. The owner's coordinator chose the tombstone
(2026-12-14).

- The script sends the tombstone right after it reads the link back. It no
  longer runs psql, and it has no SQL DELETE.
- An exit trap sends the tombstone when the script stops after the save,
  also on a signal.
- At the start, the script sends a tombstone for each smoke link that a
  killed run left.
- The tombstone state has `savedAt` and `deletedAt` set to the time of the
  call. The merge rule of M11 keeps the first save and the later
  `deletedAt`, and a delete beats every change. So the stored link becomes
  a tombstone, and the change feed gives it to each app that syncs.

Each run leaves one tombstone row in the owner's account. An app does not
show a tombstone.

## Acceptance criteria

```gherkin
Scenario: GH64-AC1 The smoke link gets a tombstone
  Given the smoke check saved its link and read it back with search
  When the check goes on
  Then it sends link.update with one state of the smoke link that has deletedAt
  And the answer has the smoke link with deletedAt
  And search then no longer finds the smoke link
```

```gherkin
Scenario: GH64-AC2 A stopped run still sends the tombstone
  Given the smoke check saved its link
  When the script stops before its own tombstone call, on an error or a signal
  Then the exit trap sends link.update with a tombstone of the smoke link
```

```gherkin
Scenario: GH64-AC3 Links of a killed run get a tombstone
  Given search finds a smoke link that an earlier run left
  When the next smoke check starts
  Then it sends link.update with a tombstone of that link before it saves its own link
  And it says how many earlier smoke links it deleted
```

```gherkin
Scenario: GH64-AC4 No SQL delete
  Given the smoke script
  When it runs
  Then it runs no psql over ssh
  And the script text has no DELETE FROM
```

```gherkin
Scenario: GH64-AC5 A failed tombstone fails the check
  Given the server refuses link.update
  When the smoke check sends the tombstone
  Then the output has a FAIL line that names the smoke link
  And the exit status is 1
```

```gherkin
Scenario: GH64-AC7 The checks of the smoke link work for an account of any size
  Given an account with more links than the smoke check can page through
  When the smoke check looks for its link before and after the tombstone
  Then it calls link.search with the address of the smoke links
  And both checks fail when an answer is wrong or when not every page was read
  And the second check fails when the first one did not find the link
```

```gherkin
Scenario: GH64-AC6 The documents
  Given docs/deployment.md
  When a person reads the smoke section
  Then it says that the smoke check uses the Migrated client of the owner's account
  And it says that the check deletes its link with a tombstone
```

## Validation plan

- `scripts/test_smoke.py` runs the script with a fake curl and a fake ssh.
- After the push, one `mise run smoke` against production. Its output is the
  evidence on #64.

## Risks

- A run that is killed with SIGKILL, or that loses the network after the
  save, leaves the link until the next run.
- The tombstone needs the clock of the Mac to be near the clock of the
  server. The server clamps a time in the future to its own clock.
