# GH-61 spec: the deployed E2E uses a test account

Issue: [#61](https://github.com/NakamaDevs/atode/issues/61). Status: done.

## Problem

Links of the deployed E2E run (`mise run e2e:deployed`) stayed in a real
account and in its apps.

## Cause

Read-only checks on the production database, 2026-12-14:

- The run used the token in `shared/api-token`. That token belongs to the
  "Migrated client" of the owner's account. So the run saved its links in
  that account.
- The cleanup of the run was `DELETE FROM link WHERE url LIKE '<root>%'`.
  A client learns of a delete only from a tombstone in the change feed
  (M11). A deleted row leaves no tombstone. The account had 0 tombstones.
- So an app that synced during the run kept the links. One app also sent a
  link back to the server after the cleanup: the row of
  `http://127.0.0.1:64304/pushed` had the client of the desktop app.

## Decision

The deployed E2E runs in its own test account. It never gets a token of
another account.

- The account has a fixed id, `00000000-0000-4000-8000-000000006101`, the
  login `atode-e2e-deployed`, and no GitHub user. So nobody can sign in to
  it, and no app of a person syncs with it.
- `scripts/e2e-deployed.sh` makes the account, one client, and the hash of
  a random token before the run, and deletes them after it. This is the
  way of the link limit check (`scripts/link-quota-deployed.sh`, #40).
- The harness is a second guard. It refuses a token of another account
  before a scenario saves a link.

A server-side guard was the other option. It needs server code that knows
of test data, and a release. The test account needs neither.

The smoke check has the same fault: it saves one link with the token of
`shared/api-token` and deletes the row. It is not in the scope of #61.
[#64](https://github.com/NakamaDevs/atode/issues/64) has it.

## Acceptance criteria

```gherkin
Scenario: GH61-AC1 The script makes the test account
  Given a run of mise run e2e:deployed
  When the script starts
  Then it deletes what a broken run left under the ids of the test account
  And it inserts the account, one client, and the SHA-256 of a new random token with psql over ssh, in one transaction
  And the client has the hash as its seed hash, so a trade for a device session does not delete the token
  And the token goes to the E2E run in ATODE_E2E_TOKEN only, and only its hash goes to the VM
```

```gherkin
Scenario: GH61-AC2 The script never reads the token of a person
  Given a run of mise run e2e:deployed
  When the script makes its ssh calls
  Then no call reads atode/shared/api-token
  And each DELETE names the id of the test account
```

```gherkin
Scenario: GH61-AC3 The script removes the test account
  Given the script made the test account
  When the run ends, also after a failure or a signal
  Then the script deletes the links of the test account and the account, with its client and its token
  And it counts the rows that are left
  And a count other than 0, or a failed delete, makes the exit status 1 and prints the account id to delete by hand
```

```gherkin
Scenario: GH61-AC4 The harness refuses another account
  Given a deployed run
  When the harness sets up or starts
  Then it asks the database one time which account has the hash of ATODE_E2E_TOKEN
  And an answer that is not the id of the test account throws before a scenario saves a link
  And the error holds no token
```

```gherkin
Scenario: GH61-AC5 The cleanup stays in the test account
  Given a deployed run that saved links under its page server root
  When the harness tears down
  Then the DELETE names the test account and that root
  And it can match no row of another account
```

```gherkin
Scenario: GH61-AC6 The run left nothing in another account
  Given the cleanup of GH61-AC5 ran
  When the harness counts the links under the page server root in every account
  Then a count other than 0 fails the run and says how many
  And a stopped server starts again, also when the cleanup fails
```

```gherkin
Scenario: GH61-AC7 No secret in the output
  Given a run of mise run e2e:deployed
  When the script ends
  Then no output, log, or evidence file holds the token
  And the check of M7-AC10 stays
```

```gherkin
Scenario: GH61-AC8 The documents
  Given docs/deployment.md and e2e/README.md
  When a person reads how the deployed E2E runs
  Then they say that it uses the test account and not shared/api-token
```

## The links that the old runs left

This is data work on production, not code. Each step needs the owner's or
the coordinator's go first.

- The rows to delete are named by id, url, and title before the delete.
- A link leaves the apps only through a tombstone. So each link gets a
  tombstone through `link.update`, the same call that an app uses. A
  tombstone for a link that the server no longer has makes a tombstone row.
- No other row of the account changes. A count of the live links before and
  after proves it.

## Validation plan

1. Unit tests of the script with a fake ssh, and of the harness with a fake
   command runner, written first.
2. `mise run verify`, `mise run e2e`.
3. `mise run e2e:deployed` on the deployed server. Then read-only queries:
   no test account, and no link under a local test root in any account.

## Result

- `mise run e2e:deployed` passed in the test account: 20 passed, 19
  skipped. After the run, the database had no test account, and the other
  account had the same number of live links.
- One `link.update` call with four tombstones removed the old links: the
  three of the issue and `http://127.0.0.1:64304/pushed` of the same run.
  The desktop app dropped the four links at its next sync. No live row of
  the account changed.
