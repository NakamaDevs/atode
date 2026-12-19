# Deploy server 0.16.0

One-time runbook for the deploy of server 0.16.0 and web 0.7.0 between two
runs of the GoodLinks import (#41). General steps:
[deployment.md](../deployment.md). Production before it runs
`0.15.0-30e840985c11`.

Run each block from the Mac, in order. Stop at the first failure. Do not
start the import again before step 9. The block of step 1 makes
`build/deploy-env.sh`, and the later blocks need it.

| Fact | Value |
|---|---|
| Migration | None. Production has the newest one, `20261215183000000-link-search` |
| Rollback | `mise run rollback -- 0.15.0-30e840985c11`. It needs no database restore |
| The API stops | Some seconds in step 4, and again in step 7. A failed install stops it for some minutes |
| Accounts that the checks write to | The synthetic E2E account. `mise run smoke` is different: it saves one link in the owner's account and leaves one tombstone |

## 1. A clean worktree of `origin/main`

`deploy.sh` refuses a worktree with an untracked file, so use a new one. All
output goes to `build/`, which Git ignores:

```sh
cd ~/Developer/nakamadevs/atode
git fetch origin
git worktree add --detach .worktrees/deploy-0.16.0 origin/main
cd .worktrees/deploy-0.16.0
mise trust
mise run dart:get
mkdir -p build/evidence/server-v0.16.0
cat > build/deploy-env.sh <<'ENV'
set -o pipefail
VM=atode-hdd.exe.xyz
EV=build/evidence/server-v0.16.0
NEW=0.16.0-$(git rev-parse --short=12 HEAD)
psql_vm() { ssh "$VM" 'cd atode/current && docker compose exec -T postgres psql -U atode -d atode -qAt -v ON_ERROR_STOP=1'; }
quiet() { psql_vm <<'SQL'
SELECT 'links '||count(*)||', last change '||max("changeSeq") FROM link;
SELECT 'articles '||count(*)||', last write '||max("updatedAt") FROM article;
SELECT 'running queries '||count(*) FROM pg_stat_activity
  WHERE datname = 'atode' AND state <> 'idle' AND pid <> pg_backend_pid();
SQL
}
baseline() {
  date -u +%Y-%m-%dT%H:%M:%SZ
  ssh "$VM" 'basename "$(readlink atode/current)"; df -h / | tail -1; free -m | sed -n 2p; cd atode/current && docker compose ps --format "{{.Service}} {{.Status}}"'
  psql_vm <<'SQL'
SELECT module||' '||version FROM serverpod_migrations ORDER BY module;
SELECT 'links live '||count(*) FILTER (WHERE "deletedAt" IS NULL)||', deleted '||count(*) FILTER (WHERE "deletedAt" IS NOT NULL) FROM link;
SELECT 'articles '||count(*) FROM article;
SELECT 'accounts '||count(*) FROM account;
SELECT 'clients '||count(*) FROM client;
SQL
}
ENV
```

`mise run dart:get` is necessary in a new worktree. The first version of this
file did not have it, so Dart used the packages of the main checkout, and the
first deploy try failed at compile time, before any upload.

Each later block starts in this worktree and reads that file. Check the
commit:

```sh
. build/deploy-env.sh
echo "$NEW"
grep '^version' packages/atode_server/pubspec.yaml apps/web/pubspec.yaml
git diff --stat 30e84098 HEAD -- packages/atode_server/migrations
gh run list --workflow release.yml --limit 1
gh run list --workflow main-verify.yml --limit 1
git status --porcelain
```

The versions are 0.16.0 and 0.7.0. The `git diff` and the `git status` print
nothing. No Release run is in progress, and Main verify passed for this
commit. When a migration shows, stop: the rollback in this file is then
wrong.

## 2. The import has stopped

```sh
. build/deploy-env.sh
quiet; sleep 60; quiet
```

The two answers are the same, with 0 running queries.

## 3. A fresh dump and the baseline

The deploy makes its own `before-$NEW.dump` too. This one is from before any
change, and the check reads its table of contents:

```sh
. build/deploy-env.sh
ssh "$VM" 'set -e; cd atode/current
  name=before-0.0.0-pre-0.16.0-$(date -u +%Y%m%dt%H%M%S)
  sh ./backup.sh "$name"
  ls -l ../../shared/backups/$name.dump
  docker compose exec -T postgres pg_restore --list < ../../shared/backups/$name.dump | grep -c "TABLE DATA"' | tee "$EV/dump.txt"
baseline | tee "$EV/before.txt"
```

The last line of the dump is a number above 0. The disk has 5 GB free or
more.

## 4. Deploy

```sh
. build/deploy-env.sh
mise run deploy 2>&1 | tee "$EV/deploy-output.txt"
```

The last line is `Deployed $NEW to https://atode.nakamadevs.com`. Then:

```sh
. build/deploy-env.sh
baseline | tee "$EV/after.txt"
diff "$EV/before.txt" "$EV/after.txt"
```

The `diff` may show the time, the release, the disk, the memory, and the
container times. The migrations and all counts must be the same.

When the install fails, it restores `before-$NEW.dump` and starts
`0.15.0-30e840985c11` by itself. Do not stop it. In a trial with as much data
as production, the restore took 2 min 42 s. On the VM it takes longer, and the
API is down in that time. Then run the smoke check and
`baseline`, and do not deploy again before the cause is known.

## 5. Schema

```sh
. build/deploy-env.sh
mise run schema:deployed && cp build/evidence/schema-deployed-output.txt "$EV/"
```

## 6. Smoke

Run it one time. The failure limit of the address is 10 in 10 minutes, and
the import uses the same address.

```sh
. build/deploy-env.sh
mise run smoke && cp build/evidence/smoke-output.txt "$EV/"
```

## 7. Deployed E2E

It stops the API for some seconds:

```sh
. build/deploy-env.sh
mise run e2e:deployed && cp build/evidence/e2e-deployed-output.txt "$EV/"
```

It skips the scenarios of #105, #106, #109, and #110, because they need a
stub GitHub. Step 8 checks these parts.

## 8. The checks of #105, #106, #109, and #110

Start it only after step 7 ended: both use the same synthetic account.

```sh
. build/deploy-env.sh
mise run e2e:account:deployed && cp build/evidence/account-deployed-output.txt "$EV/"
```

| Issue | What it proves on production |
|---|---|
| #109 | `listSessions`, `renameSession`, and `removeSession`; the links stay |
| #106 | An export is made and downloaded; the zip has the account, the links, and the article, and no token or hash; no session, another origin, and a token get 401 |
| #110 | The sign-in window has the invite section. An invite with no window, and an invite that does not exist, are refused |
| #105 | A wrong name, a session of 11 minutes, and a token cannot delete. The deletion leaves no row, ends the session and the token, and changes no other account |

It does not prove a full sign-up with a live invite (#110). That makes a
second account, so it needs its own decision.

Then look at the server log. Expected: "Not authorized" and refused calls of
the checks, and one `account_deleted` line. Not expected: `WARNING An export
failed`, a 500, or a restart:

```sh
. build/deploy-env.sh
ssh "$VM" 'cd atode/current && docker compose logs --since 30m server' |
  grep -E '"event":"account_deleted"|WARNING An export|Internal|Unhandled' | cut -c1-200
ssh "$VM" 'cd atode/current && docker compose ps --format "{{.Service}} {{.Status}}"'
```

## 9. Close the gap

```sh
. build/deploy-env.sh
baseline | tee "$EV/end.txt"
```

Against `before.txt`, only the deleted links may be higher, by 1 (the smoke
link). The accounts and clients are the same. The import can start again.
Copy the files of `$EV` to `evidence/server-v0.16.0/` in a commit on `main`,
and fill the open rows of the two `NOTES.md` files.

## Roll back

Use it when a check of step 4 to 8 fails and the fix is not clear:

```sh
mise run rollback -- 0.15.0-30e840985c11
mise run smoke
. build/deploy-env.sh
baseline
```

- No migration changed, so the old server starts on the same database. Do
  not restore a dump. A restore also removes each link that came after it.
- The web app goes back with the server. The export files in the container
  are deleted with it.
- The old `backup.sh` has no limit of 28 days. The nightly dumps go on.

Only when the data itself is wrong: stop the import, then restore the dump
of step 3 as in [Backups and restore](../deployment.md#backups-and-restore).

## The next nightly backup

The first run of the new `backup.sh` is at 03:30 UTC, plus up to 10 minutes.
The read-only dry run of the same `find` commands is in
`evidence/server-v0.16.0/prune-dry-run.txt`. After the run:

```sh
. build/deploy-env.sh
ssh "$VM" 'systemctl show atode-backup.service -p Result -p ExecMainExitTimestamp; ls -l atode/shared/backups'
```
