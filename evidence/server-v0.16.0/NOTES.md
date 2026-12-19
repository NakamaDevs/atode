## Evidence

**Draft.** The rows that say "pending" wait for the deploy. The steps are in
`docs/runbooks/deploy-server-0.16.0.md`.

Server 0.16.0 adds the account deletion (#105), the full export (#106), the
calls of the Sessions page (#109), the sign-up with an invite in the sign-in
window (#110), and the limit of 28 days for old release dumps. It also holds
`link.find` (#97), `account.findLinks` (#99), `omit` on `link.changes` (#77),
and the mirror mode (#86), which production has since
`0.15.0-30e840985c11`.

No migration came after `30e84098`. Production has the newest one,
`20261215183000000-link-search`. So a rollback to `0.15.0-30e840985c11` needs
no database restore.

### Before the deploy

| Check | Result | File |
|---|---|---|
| `mise run verify` | passed before the push | none |
| The migration folder against `30e84098` | no difference | none |
| Dry run of the new prune on the VM, read-only | The first run deletes `nightly-2026-12-13.dump` only, and the old script deletes it too. It deletes no `before-*` dump | `prune-dry-run.txt` |
| The release image with a large account, on 2 cores and 3.9 GB | see below | `small-vm-trial.txt` |
| `scripts/account_deployed.py` against the release image, local | 21 passed | `account-check-local.txt` |

### The deploy

| Check | Result | File |
|---|---|---|
| Production before | pending | `before.txt` |
| The fresh dump, read with `pg_restore --list` | pending | `dump.txt` |
| `mise run deploy` | pending | `deploy-output.txt` |
| Production after: the same migrations and counts | pending | `after.txt` |
| `mise run schema:deployed` | pending | `schema-deployed-output.txt` |
| `mise run smoke` | pending | `smoke-output.txt` |
| `mise run e2e:deployed` | pending | `e2e-deployed-output.txt` |
| `mise run e2e:account:deployed` (#105, #106, #109, #110) | pending | `account-deployed-output.txt` |

### The dump of the GoodLinks import

`before-goodlinks-import-20261218T165547Z.dump` was 19 hours old at the dry
run. Its name matches `before-*.dump`, so the nightly run of 2027-01-16
deletes it. To keep it longer, copy it to another folder, as
`docs/deployment.md` says.

### A large account on the size of the VM

The trial image is from `b9dfeb62`, the version bump before its rebase, so the
commit has another SHA on `main`. It and the Postgres image of production ran on
2 cores, with at most 1.5 GB for the server and 2.4 GB for Postgres. One
synthetic account had 140,664 links and 79,382 articles, as many as
production on 2026-12-19. The article table had 817 MB; production has
806 MB.

| Measure | Result |
|---|---|
| Time of the export | 84 s |
| Zip | 360 MB, read again without an error: 79,382 articles |
| Download | 2.7 s, on the same computer |
| Server memory | 44 MB before, 431 MB at the peak |
| Postgres memory | 284 MB at the peak |
| Another person during the export | reads: median 11 ms, at most 1.4 s; saves: at most 0.14 s |
| Deletion of the account | 4.7 s, no row left |
| Another person during the deletion | one save waited 4.4 s; no error |
| `pg_dump`, then `pg_restore` into a new database | 7 s, then 2 min 42 s |

The VM had 2.7 GB of free memory and 15 GB of free disk, so both fit. The
export file is on the disk of the VM for up to 24 hours.

Limits of this trial: the cores of an Apple Silicon Mac are not the cores of
the VM, the server ran with x86 emulation, and other work ran on the Mac. The
synthetic texts repeat, and their search index has 178 MB against about
400 MB in production. So a restore on the VM takes longer.

### Not checked

- A full sign-up with a live invite on production (#110). It makes a second
  account.
- The export and the deletion of a large account on the VM itself.
- A restore of the production dump. The trial restored a synthetic one.
