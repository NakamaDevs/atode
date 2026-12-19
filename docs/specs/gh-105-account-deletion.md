# GH-105 spec: delete an account, and GH-106: export it first

Issues: [#105](https://github.com/NakamaDevs/atode/issues/105) and
[#106](https://github.com/NakamaDevs/atode/issues/106).
Builds on [gh-53-client-sign-in.md](gh-53-client-sign-in.md) (passkeys and
web sessions), [gh-71-cloud-backup.md](gh-71-cloud-backup.md) (the backup
format), and [gh-72-restore.md](gh-72-restore.md).
Release: the server with the web app first. The clients only open a page of
that server, so each client release waits for the server deploy.

## Goal

A person selects "Delete account" in any client. The browser opens
`/delete-account` on their server. The page offers a backup of all their
data first, and the deletion second. A person with no valid web session
signs in and comes back to the same page.

## Decisions

1. **The clients delete nothing.** Each one opens `<server>/delete-account`:
   the extension options page, the desktop settings, the mobile sync screen,
   and `atode delete-account`. A device token cannot delete.
2. **One page, two steps.** Step 1 is "Download a backup". Step 2 is "Delete
   my account". The page says that nobody can undo a deletion. It does not
   force the backup.
3. **A fresh sign-in.** A deletion needs a web session that began at most 10
   minutes ago. Each sign-in with a passkey or GitHub begins a new session,
   and a use of a session does not change its start. So an old stolen cookie
   cannot delete. The time is 10 minutes because step 1 comes first. An old
   session can still download the backup.
4. **The typed account name.** The server checks the name again: the display
   name, or else the GitHub login.
5. **Return-to.** `/auth/github/start?return=/delete-account` brings the
   person back. The value must equal a path in a fixed list, which has only
   `/delete-account`. Any other value goes to `/`. The state cookie carries
   the path, and the callback checks the list again. A passkey sign-in does
   not leave the page.
6. **One transaction under the link write lock.** The deletion locks the
   account row. A link or article write waits, then finds no account, gets
   401, and stores nothing. Rows that name an account with no foreign key
   go a second time after the commit. The daily cleanup removes any later
   one.
7. **The server-token account is refused.** The server makes that account
   again at its next start.
8. **The export is a job that writes one zip.** The page starts it, asks for
   its state, and then downloads the file. A small account uses the same
   path, so there is one format and one set of checks.
9. **The export needs a web session.** A device token already has
   `atode backup` for its links and articles.
10. **One snapshot.** The job reads in one `REPEATABLE READ` transaction. It
    reads pages, so its memory does not hold the article texts.
11. **Job limits.** One job for each account, and two for the server. The job
    has no ID in any URL: the session names the account. So no request can
    name the export of another account.
12. **The file lives 24 hours** in a private temporary folder. A new export,
    a deletion, and a server start remove it too. The state is in memory, so
    after a restart the person starts the export again. No migration.
13. **The zip is a backup folder** that `atode restore` reads after it is
    unpacked: `links.json`, `articles/*.md`, `manifest.json`. Two more files
    sit beside them. `account.json` has the account, email, devices, passkey
    names, backup reports, and the notes of invites that the account made.
    `deleted-links.json` has the links that the server keeps as deleted.

## Not in this change

- The operator command that exports one account from the database, and the
  optional CSV. They stay in #106.

## Security notes

- **Known limit of the fresh sign-in.** A live session can add a passkey, add
  GitHub, set the recovery email, or make a recovery code with no fresh
  sign-in. A thief of a cookie can add their own passkey, sign in with it,
  and then delete. To close this, those calls need a fresh sign-in too. That
  changes other screens, so it needs its own decision. A deletion is still
  stricter than before this change.
- GitHub can sign a person in with no prompt when the browser has a GitHub
  session. A stolen Atode cookie alone does not give that.
- The deletion and the export calls need the exact `Origin` of the server.
  The download is a POST form for that reason.
- An export never has a token hash, a recovery-code hash, passkey key
  material, a credential ID, or a challenge.
- The log line of a deletion has row counts only.

## Retention after a deletion

"Now" is what the code does. The owner decides the numbers.

| Copy | Now | Open |
|---|---|---|
| Server database | Gone at once | - |
| Export file | Gone at once; else after 24 hours | - |
| Mirror | Follows in about a second while connected. A mirror that is off keeps its copy until it connects, or until its owner deletes it | No time limit: see below |
| Nightly dumps | 7 days, until the next nightly run | - |
| `before-<release>` dumps | 28 days, until the next nightly run, so less than 30 days | - |
| Copies on the person's devices and in their backups | Stay until the person deletes them | - |

The dump limits need a nightly dump that works. The script deletes nothing
after a failed dump, because an old dump can then be the last good one.

**No time limit for a mirror that is off.** The mirror makes no dumps, so it
has none to delete. Its copy is the database itself. No code can run on a host
that is off. A mirror that deletes itself after 30 days with no main server
could delete the last copy after the main host is lost. So the privacy policy
must not give a number for it.

**A restore brings deleted accounts back.** A dump from before a deletion
still has the account. Proposal: keep the random account ID and the time of
each deletion for 30 days outside the database, and delete those accounts
again after a restore. The ID names no person after the deletion. This is
not built: it needs the owner's decision.

## Acceptance criteria

```gherkin
Scenario: GH105-AC1 Each client opens the page of its own server
  Given a client that is signed in to a server
  When the person selects "Delete account"
  Then the browser opens /delete-account on that server
  And the client deletes nothing
```

```gherkin
Scenario: GH105-AC2 The page offers the backup before the deletion
  Given a person with a web session
  When they open /delete-account
  Then the page shows the backup first and the deletion second
  And it says that a deletion cannot be undone
```

```gherkin
Scenario: GH105-AC3 A person with no session signs in and comes back
  Given a person with no valid web session
  When they open /delete-account and sign in with a passkey or GitHub
  Then the same page shows with the backup and the deletion
```

```gherkin
Scenario: GH105-AC4 Return-to takes only a listed path
  Given a sign-in start with a return value that is not /delete-account
  When the sign-in ends
  Then the browser goes to / on the same server
```

```gherkin
Scenario: GH105-AC5 A failed GitHub sign-in stays on the page
  Given a sign-in that started on /delete-account
  When GitHub or the account rules refuse it
  Then the browser goes to /delete-account with the reason
  And there is no web session
```

```gherkin
Scenario: GH105-AC6 A deletion needs a fresh sign-in
  Given a web session that began more than 10 minutes ago
  When it asks for the deletion with the right name
  Then the server refuses and deletes nothing
  And the page asks the person to sign in again
```

```gherkin
Scenario: GH105-AC7 A deletion needs the account name
  Given a fresh web session
  When it asks for the deletion with another name
  Then the server refuses and deletes nothing
```

```gherkin
Scenario: GH105-AC8 Only the web session can delete
  Given a device token, no session, or a wrong Origin
  When it asks for the deletion
  Then the answer is 401 and nothing is deleted
```

```gherkin
Scenario: GH105-AC9 The deletion removes every row of the account
  Given two accounts with a row in each table
  When one person deletes their account
  Then no table has a row of that account
  And the other account did not change
  And the old sessions and tokens get 401
```

```gherkin
Scenario: GH105-AC10 The server-token account is refused
  Given the account that holds the server token
  When its fresh session asks for the deletion
  Then the server refuses and deletes nothing
```

```gherkin
Scenario: GH105-AC11 Writes during a deletion leave no row
  Given saves, sync pushes, article writes, and reports of one account that run
  When the person deletes the account
  Then a write that comes after the deletion gets 401
  And no table has a row of that account
```

```gherkin
Scenario: GH105-AC12 A deletion stops the export
  Given an export job or an export file of the account
  When the person deletes the account
  Then the job stops, the file is gone, and no new export starts
```

```gherkin
Scenario: GH105-AC13 Old dumps go
  Given a release dump of 28 days, a nightly dump of 7 days, and younger ones
  When the nightly backup writes a good dump
  Then the two old dumps are deleted and the younger ones stay
```

```gherkin
Scenario: GH105-AC14 The prune never takes the last backup
  Given old dumps
  When the nightly dump fails, or an install writes a release dump
  Then no old dump is deleted
```

```gherkin
Scenario: GH106-AC1 Only the signed-in person gets the export
  Given an export file of one account
  When another account, a device token, no session, or a wrong Origin asks for it
  Then no byte of the file goes out
```

```gherkin
Scenario: GH106-AC2 Another account and no export get the same answer
  Given account A with an export and account B with none
  When B asks for a download
  Then the answer is the same 404 as on a server with no export
```

```gherkin
Scenario: GH106-AC3 The export restores
  Given an account with live, archived, and deleted links, and articles
  When the person unpacks the export
  Then the backup check finds no problem
  And the records and the articles equal those of the account
```

```gherkin
Scenario: GH106-AC4 The export is one snapshot
  Given an export job that has read its first page
  When a client saves and deletes links
  Then the file has the links of the start of the job
```

```gherkin
Scenario: GH106-AC5 The export has no secret
  Given an account with tokens, passkeys, a recovery code, and a challenge
  When the person exports it
  Then no file has a hash, a key, or a credential ID of them
```

```gherkin
Scenario: GH106-AC6 The file goes after 24 hours
  Given an export file
  When 24 hours pass
  Then the file is deleted and a download gets 404
```

```gherkin
Scenario: GH106-AC7 One job for each account
  Given a running export of an account
  When the person starts another one
  Then no second job starts, and the state is that of the first job
```

```gherkin
Scenario: GH106-AC8 A large account exports
  Given an account with 150,000 synthetic links and articles
  When the person exports it
  Then the zip is complete
  And the evidence has the time, the file size, and the memory
```

## Proof

Server integration tests prove GH105-AC4 to AC12 and GH106-AC1 to AC7. Tests
of each client prove GH105-AC1. Web controller tests and a local Chrome E2E
prove GH105-AC2, AC3, AC5, and AC6. A local load run proves GH106-AC8. The
prune tests in `scripts/test_deploy_scripts.py` prove GH105-AC13 and AC14. The
deployed check waits for the server deploy and uses only the synthetic E2E
account.
