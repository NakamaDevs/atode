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

- **GH41-AC1** `Link` has `customAttributes`, an unmodifiable map, `{}`
  by default. `toJson` writes it when it is not empty, so a link with
  none keeps the stored JSON of before GH-41. `fromJson` reads it; a JSON
  object with no `customAttributes` key (an old local copy) reads as
  `{}`.
- **GH41-AC2** Validation refuses, with `ArgumentError` (or
  `FormatException` from `fromJson`): a bad namespace name, more than 32
  namespaces, a namespace value that is not an object, depth over 16, a
  non-finite number, a value that is not JSON, and a canonical encoding
  over 65,536 bytes. A link at exactly 65,536 bytes passes.
- **GH41-AC3** The canonical encoding sorts keys at every level. Two maps
  with the same content in another key order give equal links with equal
  hash codes.
- **GH41-AC4** `copyWith` keeps or replaces `customAttributes`;
  `markRead`, `archive`, and the others keep it.

### atode_sync

- **GH41-AC5** `LinkState` has `attributesChangedAt` (default `savedAt`,
  not before `savedAt`). `LinkState.created` sets it to `savedAt`.
- **GH41-AC6** `mergeLinkStates`: the later attributes clock wins the
  whole object; equal clocks pick the longer canonical text, then the
  larger; the result is the same in both merge orders. Other fields
  merge as before.
- **GH41-AC7** `clampTo` clamps `attributesChangedAt`.

### Server

- **GH41-AC8** The migration adds `customAttributes jsonb NOT NULL
  DEFAULT '{}'` and `attributesChangedAt` to `link`, and the GIN index
  with `jsonb_path_ops`. A test reads `information_schema.columns` and
  `pg_indexes` and checks the type `jsonb` and the operator class. An
  existing row gets `{}`.
- **GH41-AC9** A `@>` query on the column finds exactly the links whose
  attributes contain a given object, and `EXPLAIN` on a table with enough
  rows shows the index in use (with `enable_seqscan = off`).
- **GH41-AC10** `link.save` stores the `customAttributes` of a new link,
  and `link.list`, `link.changes`, and the save outcome return them
  unchanged (canonical text). A save of a stored link does not change
  them.
- **GH41-AC11** `link.update` merges by GH41-AC6. A state with no
  attributes and no clock (an old client) does not remove stored
  attributes.
- **GH41-AC12** `link.putAttributes`: replaces one namespace, keeps the
  others, sets `source` and `importedAt`, sets the clock and a new
  `changeSeq`; a repeat with the same value is `unchanged` and keeps
  `changeSeq`; a missing link or a tombstone is `notFound`; the link's
  own fields never change.
- **GH41-AC13** `link.putAttributes` refuses, and changes nothing, more
  than 100 items, a bad namespace, a value that is not an object, or a
  result that fails GH41-AC2 (`InvalidAttributesRequest`).
- **GH41-AC14** The server refuses a `customAttributes` that fails
  GH41-AC2 in `save` and `update` (`InvalidSaveRequest`,
  `InvalidUpdateRequest`).

### Clients

- **GH41-AC15** The client mapping (`atode_client`) carries the field
  and the clock both ways. Wire text that is not valid gives
  `FormatException`.
- **GH41-AC16** The CLI and `atode_local` sync keep the attributes of a
  pulled link in the local copy, and a push of a local change (read,
  tags) does not remove them on the server.
- **GH41-AC17** `atode list --json` prints `customAttributes` of each
  link.

### Production

- **GH41-AC18** The server release runs the migration in production. A
  read-only SQL check on the production database shows the column type
  `jsonb` and the index. A `link.list` call of the E2E test account
  (GH-61) still works, and a released Chrome extension still syncs.
- **GH41-AC19** The rollback step is written in
  `evidence/<server tag>/` before the deploy, and was checked on a local
  database: the old server image runs against the migrated database,
  because it does not read or write the new columns (a `NOT NULL` column
  with a default does not break its inserts).

## Acceptance criteria: step 2 (import)

Step 2 refines these before its build.

- **GH41-AC20** The importer has a `ImportSource` interface: read pages
  of source records, map one record to a `Link` and a namespace value.
  GoodLinks is the first implementation. A test source proves that a
  second source needs no server change.
- **GH41-AC21** The GoodLinks namespace `goodlinks` holds `fields`: every
  key of the GoodLinks link object as the CLI gave it, also unknown keys;
  and `highlights`: every highlight object of the link as
  `highlight search` gave it, sorted by `id`.
- **GH41-AC22** The import calls `link.save` (new links), then
  `link.putAttributes` for every mapped link. It never changes the link
  fields of a stored link (owner decision 6).
- **GH41-AC23** The import runs only `link search`, `highlight search`,
  and `link content --auto-download false`. A test with the fake
  `goodlinks` fails on any other subcommand or on a missing
  `--auto-download false`.
- **GH41-AC24** Article text goes to its own table through its own call,
  keyed by the account, the normalized URL, and the source, with the
  format (`markdown`), the byte length, and a SHA-256.
- **GH41-AC25** The real read-only run on the owner's library gives
  counts only: links read, mapped, created, already stored, attributes
  updated or unchanged, not found, highlights, articles stored, articles
  not cached. No title, URL, or text goes into the repository or an
  issue.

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
- **Serverpod 4 (#63).** Its migration `20261214102304395` goes to
  production first. This migration is made after it, with Serverpod 4
  tooling, so its timestamp sorts after it (coordinator, 2026-12-14).
- **Whole-object merge.** Two clients that change two namespaces at the
  same time: the later clock wins the whole object. Today only the
  server writes namespaces (`putAttributes`, under the write lock), so
  this cannot happen. A client editor of attributes needs a clock for
  each namespace first.
