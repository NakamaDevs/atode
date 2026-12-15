# GH-41 spec: keep all GoodLinks data, in `customAttributes`

Issue: [#41](https://github.com/NakamaDevs/atode/issues/41).
Milestone: Server v1.

Status: step 1 (the schema step) is in work. Step 2 (the import) starts
only after step 1 is live in production.

Sources: the research note
[`docs/research/2026-12-08-goodlinks-export.md`](../research/2026-12-08-goodlinks-export.md)
("the note"), the importer spec [GH-39](gh-39-goodlinks-import.md), the
sync spec [M11](m11-sync-changes.md), the quota spec
[GH-40](gh-40-link-quota.md), and `goodlinks --help` of GoodLinks 4.1.2.

## Goal

Atode keeps every field that GoodLinks gives for a link, its highlights,
and its cached article text. The import never changes GoodLinks. A link
gets one flexible field, `customAttributes`, so a later field or a later
source needs no new migration. Sync, the CLI JSON output, and the later
backup (#71) carry the field unchanged.

## Owner decisions (2026-12-14)

1. Keep all GoodLinks data: summary, author, word count, highlights,
   article text, and every other field of the CLI. This is the top
   priority. It reverses the coordinator decision of the same day.
2. The import uses read-only GoodLinks commands only.
3. Add a flexible per-link field, `customAttributes`, stored as `jsonb`,
   with a GIN index (`jsonb_path_ops`), so the owner can filter with `->`,
   `->>`, `@>`, and `?`.
4. Ship the schema step first: the column, the index, the migration, and
   sync and API support. Release the server, deploy it to production with
   a rollback step, and check it there. Run no import before that.
5. The import is source-neutral. GoodLinks is the first source. A later
   source (another app, a file) plugs in with no schema change. Each
   source keeps its data under its own key, with the source name and the
   import time.
6. Merge into existing links: when the URL is already saved, the link
   itself does not change. The import adds or replaces only the data of
   its own source, and never deletes another key.
7. Only one server migration goes to production at a time. The
   Serverpod 4 migration (#63) goes first. This migration is made after
   #63 is on `main`, with Serverpod 4 tooling, and ships after production
   runs Serverpod 4 (coordinator, 2026-12-14).

## What the build changed

- **`toJson` leaves out an empty map.** The atode_local snapshot test of
  the 0.6.0 storage (GH17-AC6) found that a rewrite of an old link added
  `"customAttributes": {}`. A link with no attributes now keeps its JSON
  of before GH-41, and 148,120 empty links do not each grow by 22 bytes.
- **A web client cannot tell `1.0` from `1`, and `jsonb` refuses
  `\u0000`.** The canonical form writes an integral double as an integer,
  and validation refuses NUL characters, lone surrogates, and integers
  outside ±(2^53 − 1).
- **`putAttributes` checks the name before it parses the value.** The
  name has only `[a-z0-9_-]`, so the value is parsed as the one namespace
  of a map, and the size rule runs on the result.
- **`atode list --json` always has `customAttributes`**, also `{}`, so
  the JSON shape of a link does not depend on its content.
- **Compare sorts keys first.** The server adds `source` after the keys
  of a namespace value. A compare of the raw encodings then saw a value
  with a key after `source` as changed on every run. `sameCustomAttributes`
  and `compareCustomAttributes` now sort the keys before they compare.
- **The sender is namespace-neutral.** `ImportSender(namespace:)` sends
  `ImportItem(link, value)` for any source. GoodLinks is the first user;
  a second source needs no server change (GH41-AC20).
- **The GoodLinks pager missed links.** A read-only check of the owner's
  library on 2026-12-15 compared the pager with a second reader. With
  pages of 250, the pager missed 945 of 142,025 links, and it stopped with
  "goodlinks gave the same links for another --offset". Two causes:
  GoodLinks compares fractions of a second that it does not show, and it
  gives links with one time in an order that is not stable. The pager now
  skips links that it gave before, and the default page is 1,000. Then it
  read 142,025 of 142,025 links. The fingerprint tool uses the same pager.
- **A value over the limit does not stop the link.** The importer checks
  the size with room for `source` and `importedAt`. A value that is too
  large is not sent; the link is stored and the value is counted as
  skipped (GH41-AC22).

## Steps

| Step | What | Release |
|---|---|---|
| 1 | `customAttributes` column, index, wire field, merge rule, `link.putAttributes`, client support | `server-v`, then the clients |
| 2 | Source-neutral import with the GoodLinks source: all link fields and highlights in `customAttributes`; article text in its own table | `cli-v`, and a second `server-v` for the article table |

Step 2 needs a second migration (the article table). Decision 6 explains
why article text does not go into `customAttributes`.

## Decisions

1. **Shape of `customAttributes`.** A JSON object. Each top-level key is a
   namespace: the name of one source or one feature. The value of a
   namespace is a JSON object. An empty link has `{}`.

   ```json
   {
     "goodlinks": {
       "source": "goodlinks",
       "importedAt": "2026-12-14T10:00:00.000Z",
       "fields": {"id": "…", "summary": "…", "wordCount": 1200},
       "highlights": []
     }
   }
   ```

2. **Validation** (atode_core, the same code on every client and on the
   server):
   - A namespace name matches `^[a-z][a-z0-9_-]{0,63}$`.
   - At most 32 namespaces on one link.
   - Each namespace value is a JSON object.
   - Values are JSON: object, array, string, number, `true`, `false`,
     `null`. Depth at most 16, counted from the top object.
   - The canonical UTF-8 encoding is at most 64 KiB (65,536 bytes).
     Reason: the largest GoodLinks link is about 1 KiB (a 400-character
     summary, the author, the IDs), and highlights of a heavy reader fit
     with room. Article text does not go here.
   - A number is finite. A string is valid UTF-16 (no lone surrogate).
3. **Canonical form.** Keys sorted by code unit at every level, no spaces.
   Equality, the merge tie-break, and the size limit use it. The wire
   carries the canonical text.
4. **Which fields get real columns.** A field gets a column when Atode
   itself writes, merges, or filters on it: `url`, `title`, `savedAt`,
   `readAt`, `archivedAt`, `favorite`, and `tags`. Every other field lives
   in a namespace. A source keeps its own copy of the mapped fields too
   (Decision 8), so the source data stays complete when the Atode link
   differs.
5. **Postgres type.** The column is `jsonb`. How the migration gets it:
   - Serverpod 3.4.13 makes only `json` columns for serialized fields
     (`ColumnType.json` in
     `serverpod_cli/lib/src/database/dialects/postgres.dart`).
   - Serverpod 4.2.0 has `serializationDataType: jsonb` on a field and a
     GIN index with `operatorClass: jsonbPathOps`, but only for a
     serializable Dart type (a `List`, a `Map`, or a model class).
   - A probe on the #63 branch (2026-12-14) generated
     `customAttributes: Map<String, dynamic>?, serializationDataType=jsonb`
     with a `gin` index and `operatorClass: jsonbPathOps`. The SQL was
     right (`jsonb`, `USING gin (… jsonb_path_ops)`), but Serverpod stores
     each `dynamic` value wrapped as `{"className": "Map", "data": …}` at
     every level (`dynamicFieldToJson` in `serverpod_serialization`
     4.2.0). A filter such as
     `"customAttributes" @> '{"goodlinks": {"fields": {"author": "x"}}}'`
     would then not match. `default` is also not allowed on a `Map`.
   - So the column stays out of `link_row.spy.yaml`. The migration is made
     with Serverpod 4 tooling after #63 is on `main` (coordinator,
     2026-12-14). It adds `attributesChangedAt` from the model, and these
     lines are added by hand to its `migration.sql` and `definition.sql`
     (a new database applies that file):

     ```sql
     ALTER TABLE "link" ADD COLUMN "customAttributes" jsonb NOT NULL DEFAULT '{}'::jsonb;
     CREATE INDEX "link_custom_attributes_idx" ON "link" USING gin ("customAttributes" jsonb_path_ops);
     ```

     `PostgresLinkStore` reads and writes the column with SQL and an
     explicit `::jsonb` cast, in the same transaction as the row write.
     A Serverpod row write does not name the column, so it keeps it.

   `jsonb_path_ops` supports `@>` (and the `@?`, `@@` path operators)
   with a smaller index than the default class. `?` and `->>` work on the
   column, but they do not use this index. A frequent `?` or `->>` filter
   gets its own index (see [Promote a field](#promote-a-field-later)).
6. **Article text has its own table (step 2).** A cached article is about
   10 to 14 KB of Markdown (measured 2026-12-14 on 40 recent links). In
   `customAttributes` it would go to every client in every sync page, and
   the Chrome extension keeps its local copy in `chrome.storage.local`.
   The reader (#73) and the backup (#71) read it with their own call.
7. **Merge rule (M11 extension).** `customAttributes` has one clock,
   `attributesChangedAt`. Null means `savedAt`. In `mergeLinkStates`, the
   later clock wins the whole object. On equal clocks, the longer
   canonical text wins, then the larger by code unit. So an old client
   that sends no attributes (null clock, `{}`) never removes them.
   `clampTo` clamps the clock like the others.
8. **`link.putAttributes` (the import write).** It takes at most 100
   items `{normalizedUrl, namespace, value}`. For each live link it
   replaces only that namespace. The server sets `value.source` to the
   namespace name and `value.importedAt` to its own time, and it sets
   `attributesChangedAt` to its own time and gives the row a new
   `changeSeq`. When the stored namespace equals `value` without
   `importedAt`, nothing changes and the outcome is `unchanged`, so a
   repeated import adds nothing to the change feed. Other namespaces never
   change. A missing link or a tombstone gives `notFound` and changes
   nothing: the import never brings back a link that the user deleted.
   The link's own fields never change.
9. **`link.save` and `link.update` carry the field.** `LinkData` gets
   `customAttributes` (canonical JSON text, nullable: an old client sends
   none, read as `{}`). `LinkStateData` gets `attributesChangedAt`
   (nullable). A save of a new link stores the attributes with the clock
   `savedAt`. A save of a stored link changes nothing (GH-39 Decision 4).
10. **Matching rule.** The account and `normalizedUrl`, from
    `normalizeUrl` of atode_core (M1): lower-case scheme and host, no
    default port, no fragment, no trailing `/` on the path, and the other
    rules of `normalize_url.dart`. Two GoodLinks links with one normalized
    URL write to one Atode link. The later write of the same namespace
    wins whole (the newer `importedAt`), and the import counts the
    duplicate.
11. **Old clients.** Serverpod ignores JSON keys that a model does not
    know, so released clients keep working. They drop the field from
    their local copy, and they push states with the `savedAt` clock,
    which loses to the server's clock (Decision 7). New clients keep the
    field in `Link.toJson`, so the local copy, the CLI `--json` output,
    and a later export carry it unchanged.
12. **No new quota.** `customAttributes` is bounded by 64 KiB a link and
    the link limit (GH-40): 250,000 links × 64 KiB is the worst case
    (16 GB). The expected GoodLinks case is about 1 KiB × 148,120 links,
    about 150 MB before TOAST compression.

### Promote a field later

A namespace field that many queries need can become a column with no
client change:

1. **Generated column** (read-only, always in step):

   ```sql
   ALTER TABLE "link" ADD COLUMN "goodlinksWordCount" integer
     GENERATED ALWAYS AS ((("customAttributes" -> 'goodlinks' -> 'fields' ->> 'wordCount'))::integer) STORED;
   CREATE INDEX ON "link" ("goodlinksWordCount");
   ```

   Postgres 18 also has virtual generated columns; use `STORED` when the
   column has an index.
2. **Expression index** (no column): `CREATE INDEX ON "link" (("customAttributes" -> 'goodlinks' ->> 'author'));`
   or a `?` index: `CREATE INDEX ON "link" USING gin (("customAttributes" -> 'goodlinks'));`.
3. **Real column** (Atode writes or merges it): add the field to
   `link_row.spy.yaml` and to atode_core `Link`, make the migration with
   `mise run server:generate create-migration`, copy the values with an
   `UPDATE … SET "x" = ("customAttributes" -> 'ns' ->> 'x')` in the same
   migration, and give it an M11 clock if clients can change it. Keep the
   namespace copy: it is the source record.

Each promotion is one migration and goes through the one-at-a-time rule.

## Acceptance criteria: step 1 (schema)

A test proves a criterion when its name starts with the criterion ID.

### atode_core

```gherkin
Scenario: GH41-AC1 A link carries customAttributes
  Given a Link with no customAttributes
  When the link is made, written with toJson, and read with fromJson
  Then customAttributes is an unmodifiable empty map
  And toJson writes the key only when the map is not empty
  And a JSON object with no customAttributes key reads as an empty map
```

```gherkin
Scenario: GH41-AC2 Validation refuses attributes that break a limit
  Given a customAttributes value
  When a Link is made with it, or fromJson reads it
  Then a bad namespace name, more than 32 namespaces, or a namespace value that is not an object is refused
  And depth over 16, a number that is not finite, a value that is not JSON, or NUL in a string is refused
  And an integer outside plus or minus 2^53 - 1, or a canonical encoding over 65,536 bytes, is refused
  And the refusal is ArgumentError, or FormatException from fromJson
  And a value of exactly 65,536 bytes passes
```

```gherkin
Scenario: GH41-AC3 The canonical encoding ignores key order
  Given two maps with the same content in another key order
  When two links are made with them
  Then the links are equal and have equal hash codes
  And the canonical encoding sorts the keys at every level
```

```gherkin
Scenario: GH41-AC4 Link changes keep the attributes
  Given a link with customAttributes
  When copyWith, markRead, archive, or another change runs
  Then the attributes stay the same
  And copyWith with customAttributes replaces them
```

### atode_sync

```gherkin
Scenario: GH41-AC5 A link state has an attributes clock
  Given a LinkState
  When it is made with no attributesChangedAt
  Then attributesChangedAt is savedAt
  And a value before savedAt is refused
```

```gherkin
Scenario: GH41-AC6 The later attributes clock wins the whole object
  Given two states of one link with different attributes
  When mergeLinkStates merges them in both orders
  Then the later attributes clock gives the whole object
  And on equal clocks the longer canonical text wins, then the larger
  And both orders give the same result, and other fields merge as before
```

```gherkin
Scenario: GH41-AC7 clampTo clamps the attributes clock
  Given a state with an attributesChangedAt after the limit
  When clampTo runs
  Then attributesChangedAt is the limit
```

### Server

```gherkin
Scenario: GH41-AC8 The migration adds a jsonb column and a GIN index
  Given a database with the migration applied
  When a test reads information_schema.columns and pg_indexes
  Then link has customAttributes of type jsonb, not null, with the default '{}'
  And link has attributesChangedAt
  And link_custom_attributes_idx is a gin index with jsonb_path_ops
  And a row that was written with no customAttributes has '{}'
```

```gherkin
Scenario: GH41-AC9 A containment query uses the index
  Given links with different attributes
  When a query filters with "customAttributes" @> an object
  Then it finds exactly the links whose attributes contain the object
  And EXPLAIN with enable_seqscan off shows link_custom_attributes_idx
```

```gherkin
Scenario: GH41-AC10 Save and the sync calls carry the attributes
  Given a new link with customAttributes
  When link.save stores it
  Then link.list, link.changes, and the save outcome return the same canonical text
  And a save of a stored link does not change its attributes
```

```gherkin
Scenario: GH41-AC11 Update merges the attributes
  Given a stored link with attributes
  When link.update sends a state
  Then the attributes merge by GH41-AC6
  And a state from an old client, with no attributes and no clock, keeps the stored attributes
```

```gherkin
Scenario: GH41-AC12 putAttributes replaces one namespace
  Given a stored link with two namespaces
  When link.putAttributes sends a value for one namespace
  Then that namespace is replaced, with source and importedAt set by the server
  And the other namespace and the link fields do not change
  And the clock and the changeSeq move
  And a repeat with an equal value, in any key order, is unchanged and keeps the changeSeq
  And a missing link or a tombstone is notFound
```

```gherkin
Scenario: GH41-AC13 putAttributes refuses a bad request
  Given a putAttributes request
  When it has more than 100 items, a bad namespace, a value that is not an object, or a result that fails GH41-AC2
  Then the server answers InvalidAttributesRequest
  And it changes nothing
```

```gherkin
Scenario: GH41-AC14 Save and update refuse bad attributes
  Given a save or an update with customAttributes that fail GH41-AC2
  When the server reads it
  Then save answers InvalidSaveRequest and update answers InvalidUpdateRequest
```

### Clients

```gherkin
Scenario: GH41-AC15 The client mapping carries the attributes
  Given a link with attributes and an attributes clock
  When atode_client maps it to the wire and back
  Then the attributes and the clock are the same
  And wire text that is not valid gives FormatException
```

```gherkin
Scenario: GH41-AC16 Local sync keeps the attributes
  Given a pulled link with attributes
  When the CLI or atode_local keeps it and later pushes a local change
  Then the local copy has the attributes
  And the push does not remove them on the server
```

```gherkin
Scenario: GH41-AC17 The list command prints the attributes
  Given a link with attributes
  When atode list --json runs
  Then each link has customAttributes
```

### Production

```gherkin
Scenario: GH41-AC18 Production runs the migration
  Given the server release with the migration is deployed
  When a read-only SQL check runs on the production database
  Then customAttributes is jsonb and link_custom_attributes_idx exists
  And link.list of the E2E test account works
  And a released Chrome extension still syncs
```

```gherkin
Scenario: GH41-AC19 The rollback step is safe
  Given the rollback step in evidence/<server tag>/
  When the old server image runs against a migrated local database
  Then it starts and serves, because it does not read or write the new columns
```

## Acceptance criteria: step 2 (import)

```gherkin
Scenario: GH41-AC20 A second source needs no server change
  Given a sender for the namespace of a test source
  When it sends links with namespace values
  Then the server stores each value under that namespace
  And the namespace of another source does not change
```

```gherkin
Scenario: GH41-AC21 The goodlinks namespace keeps all GoodLinks data
  Given a GoodLinks link with known fields, an unknown field, and highlights
  When the import maps it
  Then fields holds every key of the link object as the CLI gave it
  And highlights holds every highlight object of the link, sorted by id
  And the import reads the highlights with highlight search only
```

```gherkin
Scenario: GH41-AC22 The import never changes a stored link
  Given a link that the account already holds
  When the import sends it
  Then link.save leaves the link as it is
  And link.putAttributes adds or replaces only the goodlinks namespace
  And a second run counts every value as unchanged
  And a value over the limit stores the link with no namespace, and is counted
```

```gherkin
Scenario: GH41-AC23 The import uses only read-only GoodLinks commands
  Given the fake goodlinks that fails on any other subcommand
  When the import runs
  Then it runs only link search and highlight search
```

```gherkin
Scenario: GH41-AC24 A checkpoint of an older version starts again
  Given a checkpoint of schema 1
  When the import starts
  Then it reads the library from the start
  And it prints a note
```

```gherkin
Scenario: GH41-AC25 The real run gives counts only
  Given the owner's GoodLinks library
  When the read-only import runs
  Then the evidence holds counts only
  And no title, URL, or text goes into the repository or an issue
```

Article text (Markdown from `link content --auto-download false`) is a
later change, with its own table and a second migration. It is ordered
with the coordinator after step 1 is live.

## Real read-only run plan (GH41-AC25)

The run uses the owner's library and the production account. It starts
only after the coordinator says to start. Its evidence holds counts and
hashes only.

### Before the run

1. The server in production has the migration: the deploy checks of
   GH41-AC18 passed.
2. The CLI release with this import is out: `cli-v0.7.0` or later. It
   holds the pager fix. The run uses that binary.
3. The clients can hold the library. A load test (#77) showed that each
   client keeps all links in one stored value, so a first sync of
   142,000 links takes hours and breaks the Chrome extension. The run
   waits for the per-link store and the minimum client version guard of
   #77, and for the extension release with `unlimitedStorage` (#76).
   Measured on 2026-12-15, before that change:

   | Client | 142,025 links |
   |---|---|
   | Mobile and extension (`atode_local`), first sync | about 36 h on a Mac: one full write of the store for each link, 12.7 µs for each stored link |
   | Desktop and CLI, one store write | 1.9 s, 143 MiB of files, 1.36 GB peak memory |
   | Desktop and CLI, read all links | 4.0 s |

4. The server has room. The account limit is the default 250,000 links
   (`maxLinks` is null, and `guard.env` sets no limit). The `link` table
   with GoodLinks data for 148,120 synthetic links was 227 MiB, of which
   123 MiB is the data and its GIN index. The VM had 17 GB free.
5. GoodLinks runs with no window: `open -gj -a GoodLinks`. If it did
   not run before, quit it after the run.
6. Take the first fingerprint, in `packages/atode_cli`:
   `dart run tool/goodlinks_fingerprint.dart >| <scratch>/before.json`.
   It uses only `link search` and `highlight search`, and reads links by
   saved time with the import pager. It prints counts and SHA-256 values.
   (A first version paged by `--offset` only. It was still running after
   33 minutes, because a deep offset is slow in GoodLinks.)
7. Run `atode import goodlinks --dry-run --json >| <scratch>/dry.json`.
   It records `read`, `toSend`, the skip counts, `highlights`, and
   `attributesBytes`.

### Stop rules

- Stop when the dry run fails or reads a different link count than the
  fingerprint.
- Stop when a gate of "Before the run" is not met.
- Stop on any GoodLinks subcommand other than the two read commands.
  The tests prove this (GH41-AC23), and the run sees only the command's
  own output.

### The run

1. `atode import goodlinks --yes --json --quiet >| <scratch>/run.json`,
   to the production profile. A stop is safe: the same command goes on from the checkpoint.
2. Take the second fingerprint to `<scratch>/after.json`. It must be
   equal to the first one. A change means that GoodLinks changed during
   the run. Then check `modifiedAt` of the changed links, because the
   owner can use GoodLinks at the same time.
3. Run the same import again with `--restart`, to
   `<scratch>/repeat.json`. Every value must be `unchanged`, and `new`
   must be 0.
4. Check in production, as counts only: the links with a `goodlinks`
   namespace
   (`"customAttributes" @> '{"goodlinks": {"source": "goodlinks"}}'`),
   and that the count of links did not change for the links that the
   account held before. Write the two counts to
   `<scratch>/production.json` as
   `{"liveLinks": N, "goodlinksNamespace": N}`.

### Evidence

`evidence/cli-v<version>/goodlinks-run.md` holds: the two fingerprints,
the dry-run counts, the run counts, the second-run counts, and the
production counts. It holds no ID, title, URL, tag, or text. The scratch
files are deleted after the run.

`scripts/goodlinks_run_evidence.py` writes the table from the six
scratch files:

```sh
scripts/goodlinks_run_evidence.py --before before.json --dry-run dry.json \
  --run run.json --after after.json --repeat repeat.json \
  --production production.json
```

It copies only named counts, never an ID, a time, or the text of a
warning. It exits 1 when the fingerprints differ, a step did not
finish, or the second run changed a value or stored a new link.

## Risks

- **Local copy size.** About 1 KiB more for each GoodLinks link in the
  local copy of each client (about 150 MB for 148,120 links). The Chrome
  extension and the mobile app keep the full list. Check the extension
  storage before the import; a later change can keep only some
  namespaces on a client.
- **Hand-made column.**
  `serverpod create-migration` does not know the column. A later
  migration that recreates `link` would drop it. The migration test
  (GH41-AC8) runs on every verify, so such a migration fails it.
  Each later migration writes a new `definition.sql` from the model, and
  a new database applies only that file. So each later migration must
  add the two lines of Decision 5 to its `definition.sql` by hand. The
  test database is new, so GH41-AC8 fails when a migration forgets them.
- **Start warning.** On each start, Serverpod 4.2.0 compares the database
  with the model (`verifyDatabaseIntegrity`) and logs: `Table "link" is
  not like the target database: Missing Column "customAttributes"`, then
  `Database does not match target state.` The check only logs; the
  server starts and serves (GH41-AC18). This is the one expected warning.
  Any other mismatch in that log is real drift.
- **Rollback logs an error.** A release from before this migration
  starts with `--apply-migrations` and finds a migration version that it
  does not know. Serverpod 4.2.0 logs `Failed to apply database
  migrations` and `DB has migration version … not found in the project
  files`, and the server keeps starting. The older release does not read
  or write the new columns. A local test on 2026-12-14 proved this: the
  link tests of `ca27c2df` passed on a migrated database, and its server
  started and answered (GH41-AC19). The rollback keeps the columns.
- **Serverpod 4 (#63).** Its migration `20261214102304395` goes to
  production first. This migration is made after it, with Serverpod 4
  tooling, so its timestamp sorts after it (coordinator, 2026-12-14).
- **Whole-object merge.** Two clients that change two namespaces at the
  same time: the later clock wins the whole object. Today only the
  server writes namespaces (`putAttributes`, under the write lock), so
  this cannot happen. A client editor of attributes needs a clock for
  each namespace first.
