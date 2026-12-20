# GH-41 spec: keep all GoodLinks data, in `customAttributes`

Issue: [#41](https://github.com/NakamaDevs/atode/issues/41).
Milestone: Server v1.

Status: steps 1 to 3 are released. The real import ran from 2026-12-18
to 2026-12-20. See "What was done" at the end of the run plan.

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
| 2 | Source-neutral import with the GoodLinks source: all link fields and highlights in `customAttributes` | `cli-v` |
| 3 | Article text in its own table, read on demand, in the import, the backup, and the restore (see "Step 3: article text") | `server-v` with a second migration, then `cli-v` and `desktop-v` |

Decision 6 explains why article text does not go into `customAttributes`.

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

```gherkin
Scenario: GH41-AC50 The import reads the links that --added-after alone leaves out
  Given a synthetic library where a request with --added-after and no --added-before leaves out 4 seconds of links
  When the pager reads the library
  Then it reads every link one time
  And each request with --added-after also has --added-before
```

GoodLinks 4.1.2 can leave out whole seconds when a `link search` request
has `--added-after` and no `--added-before`. On the owner's library, the
pager read 142,025 of 148,481 links and gave no warning. A bulk save put
7,753 links into 5 seconds, and 6,337 of them were left out. Another 119
links in 118 other seconds were left out too. The same request with
`--added-before` gave each link. So each pager request with
`--added-after` also sends `--added-before 2100-01-01T00:00:00Z`. With
that change, a read-only pager run read 148,481 links, the count that the
GoodLinks app shows (2026-12-19). A month-by-month list with both limits
gave the same IDs, apart from 2 links saved at 1970-01-01T00:00:00Z.

Article text (Markdown from `link content --auto-download false`) is
step 3, with its own table and a second migration.

## Step 3: article text

The desktop reader (#73 step 3) shows the article text of a link.
GoodLinks keeps a cached copy of many articles, and its CLI gives it as
Markdown. Step 3 stores that text on the server, reads one article on
demand, and carries the text in the backup (#71) and the restore (#72).

### Measured (2026-12-15, read-only, counts only)

`goodlinks link content <id> --format markdown --auto-download false`,
on 120 links (60 of the oldest 1,000 and 60 of the newest 1,000):

| Fact | Value |
|---|---|
| Links with cached text | 70 of 120 (58 %); 278 of the newest 300 (93 %) |
| A link with no cached text | exit code 1, `Error: Not Found` (the same as an unknown ID) |
| A temporary failure | exit code 1, `Error: Unable to reach the GoodLinks API…` (1 call of 420) |
| Time of one call | median 0.072 s, 90th percentile 0.187 s, largest 1.6 s |
| Size of the text | median 3,854 B, mean 12,344 B, 90th percentile 15,865 B, largest 396,765 B |

For 142,025 links that gives about 80,000 articles and about 1 GB of
Markdown, and about 3 to 4 hours of `link content` calls in one import.

### Decisions

9. **One table, one row for each link.** The table `article` has the
   columns `linkId` (a relation to `link`, unique, `onDelete=Cascade`),
   `markdown`, `source`, `sha256` (of the UTF-8 Markdown, 64 lowercase
   hex digits), `bytes`, and `updatedAt`. The account comes from the
   link, so the account merge of the bootstrap (M8) moves the articles
   with their links, with no change. The table is in the Serverpod
   model, so its migration needs no hand-made line. The migration must
   still copy the two `customAttributes` lines of Decision 5 into its
   `definition.sql` (see Risks).
10. **Not in the sync feed.** An article write changes no `link` row: no
    `changeSeq`, no clock. `LinkData` has no article field. So the sync
    pages, the local copy of each client, and the Chrome extension do
    not grow.
11. **The endpoint `article`.** Each call needs an API token, and sees
    only the links of the token's account.
    - `read(normalizedUrl)` gives `ArticleData {normalizedUrl, markdown,
      source, sha256, bytes, updatedAt}`, or null when the account has no
      live link with that key or the link has no article.
    - `readMany(normalizedUrls)`, at most 50 keys, gives the articles
      that exist, in request order.
    - `digests(after, limit)`, `limit` at most 1,000, gives
      `{normalizedUrl, sha256, bytes}` of the live links with an article,
      sorted by `normalizedUrl`, after the key `after` (empty for the
      start), and `hasMore`. The backup uses it to find what changed.
    - `put(updates)` takes at most 50 `ArticleUpdate {normalizedUrl,
      markdown, source}` and at most 1 MiB of Markdown in all. It gives
      one result for each, in request order: `stored`, `unchanged` (the
      same `sha256` is stored), or `notFound` (no live link). The server
      computes `sha256`, `bytes`, and `updatedAt`. `source` follows the
      namespace rule of Decision 2.
    - `put` with `onlyIfMissing: true` (the restore) gives `kept`, and
      changes nothing, when the link already has an article.
12. **Limits.** One article is at most 1 MiB (1,048,576 bytes) of UTF-8.
    The text must be valid UTF-8 and have no NUL. A `put` that breaks a
    limit throws `InvalidArticleRequest` and stores nothing. The import
    skips a larger article and counts it. The server `maxRequestSize`
    goes from 512 KiB to 3 MiB. JSON writes a quote or a line end as two
    bytes, so 1 MiB of Markdown is at most 2 MiB on the wire.
13. **A deleted link loses its article.** When a link becomes a
    tombstone, by `delete`, by a sync merge, or by the archive cleanup,
    the same transaction deletes its article row. A link that comes back
    later has no article until the next import. The text is data of the
    user, so a delete removes it.
14. **The import.** For each link of a page, after the page is saved,
    the import runs `goodlinks link content <id> --format markdown
    --auto-download false`. `--auto-download false` is required: then
    GoodLinks only reads its cache, and it never downloads. Exit code 1
    with `Error: Not Found` means "no cached text". Every other failure
    is retried, at most 3 times. When every try fails, the article of
    that link is "unavailable": the link and its namespace are still
    sent, with no article, and the import goes on. On the owner's
    library, one link made GoodLinks give "Unable to reach the GoodLinks
    API" after about 61 s on every try, in the Markdown and the HTML
    format, while other requests got an answer (2026-12-18). Three
    unavailable links in a row stop the import, because then GoodLinks
    is down. The texts go to `article.put` in
    batches of Decision 11, with `source` `goodlinks`. The page
    checkpoint moves only after the articles of the page are sent, so a
    stop repeats that page and `put` gives `unchanged`. `--no-articles`
    turns the step off. A dry run reads the texts too and counts them.
    The counts are `articles {found, stored, unchanged, none, tooLarge,
    unavailable, notFound, bytes}`. `found` is the texts to send; a dry run has no
    `stored`, `unchanged`, or `notFound`.
15. **The backup.** A backup gets the articles from the server, so a
    device that is not signed in writes no articles. A device keeps a
    mirror of the articles, `articles/` in its profile folder, one file
    for each article, named by the SHA-256 of the normalized URL. Before
    a backup it reads `digests`, gets only the changed articles with
    `readMany`, and deletes the files of the keys that are gone. The
    backup copies the mirror to `articles/<name>.md`. The manifest lists
    each file with its `bytes` and `sha256` (GH71-AC2), and has
    `articleCount` and `articles`: `{normalizedUrl, source, name}` for
    each. `formatVersion` stays 1: an older reader checks the files and
    reads only `links.json`.
16. **The restore.** It reads the articles of the manifest. It sends
    each article of a link that is live after the restore, with
    `onlyIfMissing: true`, so a restore never replaces newer text. The
    plan counts `articles {add, kept, noLink}`.
17. **Releases.** Step 3a: the server (table, endpoint, delete rule,
    request size), one migration in the deploy order. Step 3b:
    `atode_client` and the CLI import. Step 3c: `atode_backup`, the CLI
    backup and restore, and the desktop backup. The reader (#73 step 3)
    uses `article.read` after step 3a is live.

## Acceptance criteria: step 3 (article text)

### Server

```gherkin
Scenario: GH41-AC26 The migration makes the article table
  Given a new database
  When all migrations run
  Then the table article has linkId, markdown, source, sha256, bytes, and updatedAt
  And linkId is unique and refers to link with ON DELETE CASCADE
  And the column customAttributes and its index still exist
```

```gherkin
Scenario: GH41-AC27 put stores an article and gives its digest
  Given a live link of the account
  When the client puts Markdown with source "goodlinks" for its key
  Then the result is stored
  And read gives the same Markdown, the source, its SHA-256, and its size in bytes
```

```gherkin
Scenario: GH41-AC28 The same text again is unchanged
  Given a link with a stored article
  When the client puts the same Markdown again
  Then the result is unchanged
  And updatedAt does not change
```

```gherkin
Scenario: GH41-AC29 An article write is not in the sync feed
  Given a client that read the change feed to its end
  When an article is put for one of its links
  Then the change feed has no new change
  And the link has the same changeSeq and clocks
```

```gherkin
Scenario: GH41-AC30 A missing or deleted link gives notFound
  Given an account with a tombstone and no link for a second key
  When the client puts an article for each key
  Then both results are notFound
  And no article row exists for them
```

```gherkin
Scenario: GH41-AC31 Each account sees only its own articles
  Given two accounts that have a link with the same normalized URL
  When the first account puts an article
  Then read for the second account gives null
  And the digests of the second account are empty
```

```gherkin
Scenario: GH41-AC32 put refuses a request over a limit
  Given a put with 51 articles, or with 1 MiB and 1 byte of Markdown in one article or in all, or with a NUL, or with a source that is not a namespace name
  When the client sends it
  Then the server throws InvalidArticleRequest
  And it stores nothing of the batch
```

```gherkin
Scenario: GH41-AC33 A deleted link loses its article
  Given three links with articles
  When one is deleted, one becomes a tombstone through a sync merge, and one is removed by the archive cleanup
  Then no article row exists for the three links
  And the articles of the other links stay
```

```gherkin
Scenario: GH41-AC34 digests and readMany page through the articles
  Given 2,500 live links with articles and 1 tombstone
  When the client reads digests with limit 1000 from the start until hasMore is false
  Then it gets 2,500 digests once each, sorted by normalizedUrl
  And readMany of 50 of those keys gives the 50 articles in request order
  And readMany with 51 keys throws InvalidArticleRequest
```

```gherkin
Scenario: GH41-AC35 onlyIfMissing keeps the stored text
  Given a link with a stored article
  When the client puts other Markdown with onlyIfMissing true
  Then the result is kept
  And read gives the first Markdown
```

```gherkin
Scenario: GH41-AC36 A 1 MiB batch fits the request size
  Given the server config of production
  When a put has one article of 1,048,576 bytes of quotes and line ends
  Then its JSON body is smaller than maxRequestSize of 3 MiB
```

### The import

```gherkin
Scenario: GH41-AC37 The import stores the cached article text
  Given a synthetic library of 995 links where 600 have cached Markdown, one has 1 MiB and 1 byte, and one call fails once with "Unable to reach the GoodLinks API"
  When the import runs to a real server
  Then 599 articles are stored with source "goodlinks"
  And the counts are stored 599, none 395, tooLarge 1, and one retry
  And each request is link content <id> --format markdown --auto-download false
```

```gherkin
Scenario: GH41-AC38 A second import changes no article
  Given the import of GH41-AC37 finished
  When the same import runs again with --restart
  Then every article result is unchanged
  And the server stored no new article row
```

```gherkin
Scenario: GH41-AC39 A stop repeats the articles of one page
  Given a stop after the links of page 2 and before its articles were sent
  When the import goes on from the checkpoint
  Then it reads the articles of page 2 again
  And each article is stored once
```

```gherkin
Scenario: GH41-AC40 --no-articles reads no article
  Given a synthetic library with cached articles
  When the import runs with --no-articles
  Then no request uses link content
  And the summary has no articles counts
```

```gherkin
Scenario: GH41-AC41 The dry run counts the articles and sends nothing
  Given a synthetic library with cached articles
  When the import runs with --dry-run
  Then the summary has the article counts and bytes
  And the server got no call
```

```gherkin
Scenario: GH41-AC49 A link with no article answer keeps its link and its data
  Given a synthetic library where the article read of one link fails on every try
  When the import runs
  Then the import finishes, and that link and its GoodLinks data are stored with no article
  And articles.unavailable is 1, and skippedIds has that link with the reason article-unavailable
  And three such links in a row stop the import with goodlinks_failed
```

```gherkin
Scenario: GH41-AC52 A run with --articles-for-new-links reads the articles of new links only
  Given a synthetic library of 600 links, 300 of them on the server before the run
  When the import runs with --articles-for-new-links
  Then it reads the article of each of the 300 new links and of no other link
  And articles.skippedKnown is 300
  And a run that stopped after it saved links with no article reads their articles when it goes on
  And without the option every article is read, and the summary has no skippedKnown count
  And the option with --dry-run or --no-articles is a usage error
```

`--articles-for-new-links` is off by default. At the start of an import,
it reads the normalized URLs of the live links of the account with
`link.changes` and `omit: ['goodlinks']`, which gives no GoodLinks data and
no article. It keeps their 64-bit FNV-1a hashes, with no URL, in
`import/goodlinks-known.json` of the profile until the import finishes. A
run that goes on after a stop uses that file. So a link that the stopped
run saved with no article is still new, and its article is read.

The real run used the option for the first `--restart` run of step 6
(2026-12-20). Step 4 asked GoodLinks for the article of each of the
141,997 links, so only the 6,456 links that the old pager left out
needed a read. The coordinator stopped that run after 3 pages, and the
second `--restart` run was not done. See "What was done" below.

What the real run does not prove:

- A link that had no cached article in step 4 (61,642 links) is not
  asked again. If GoodLinks cached its text later, Atode does not get it.
- A stored article is not compared with the cached text of GoodLinks now.
- The 43 articles over 1 MiB stay skipped.

```gherkin
Scenario: GH41-AC42 The import output has no article text
  Given synthetic articles that contain the word "synthetic-article-text"
  When the import runs with --json, with and without --quiet
  Then no output and no file of the profile has that word
```

### Backup and restore

```gherkin
Scenario: GH41-AC43 The backup carries the articles
  Given a signed-in device and an account with 3 links, 2 of them with articles
  When the device makes a backup
  Then the backup has articles/<name>.md for the 2 articles, byte for byte
  And the manifest lists each file with bytes and sha256, and has articleCount 2
  And checkBackup finds no problem
```

```gherkin
Scenario: GH41-AC44 A second backup gets only the changed articles
  Given a backup was made
  When one article changes on the server and one link is deleted
  Then the next backup calls readMany for the changed key only
  And the mirror has no file for the deleted link
```

```gherkin
Scenario: GH41-AC45 A backup with a damaged article file is damaged
  Given a backup with an article file
  When one byte of the article file changes
  Then checkBackup reports that file
  And the restore refuses the backup
```

```gherkin
Scenario: GH41-AC46 The restore adds missing articles and keeps newer ones
  Given a backup with 3 articles and an account where link A has another article, link B has none, and link C is deleted
  When the restore runs
  Then the plan has articles add 1, kept 1, noLink 1
  And after the restore the article of B is the backup text and the article of A did not change
```

```gherkin
Scenario: GH41-AC47 An older backup restores with no articles
  Given a backup of format version 1 with no articles
  When the restore runs
  Then it restores the links as before
  And the plan has articles add 0, kept 0, noLink 0
```

## Real read-only run plan (GH41-AC25, GH41-AC48)

The run uses the owner's library and the production account. It starts
only after the coordinator says to start. Its evidence holds counts and
hashes only. `<scratch>` is a new folder outside the repository. It is
deleted after the evidence is written.

### Gates

1. Production has the article store. Server 0.15.0 (`437bfaef`) is
   deployed, with the migration `20261215053420144-article-text`. A
   call of `article.digests` with no token answers HTTP 401 (checked
   2026-12-15). Server 0.14.0 answered 404. The read-only schema check
   of the `article` table is the first step of "Before the run".
2. The clients can hold the library. A load test (#77) showed that each
   client kept all links in one stored value, so a first sync of
   142,000 links took hours. The run waits for the releases of #77 that
   move the CLI, the local MCP server, and the desktop app to the bucket
   store. The Chrome extension does not keep the full store: it reads
   from the server (owner decision, 2026-12-15). So the run also waits
   for extension 0.13.0, the online popup of #77. Measured on
   2026-12-15, before the bucket store:

   | Client | 142,025 links |
   |---|---|
   | Mobile and extension (`atode_local`), first sync | about 36 h on a Mac: one full write of the store for each link, 12.7 µs for each stored link |
   | Desktop and CLI, one store write | 1.9 s, 143 MiB of files, 1.36 GB peak memory |
   | Desktop and CLI, read all links | 4.0 s |

3. The CLI release holds the article import (`8b1e6457`) and the
   bucket store. The run uses that installed binary, not `dart run`. Its
   version names the evidence folder.
4. The server has room. The account limit is the default 250,000 links
   (`maxLinks` is null, and `guard.env` sets no limit). The `link` table
   with GoodLinks data for 148,120 synthetic links was 227 MiB. The
   article text adds about 1 GB (Step 3, Measured). The VM must have at
   least 5 GB free before the run.
5. The coordinator says to start.

### Before the run

1. Check production with SQL in a read-only transaction, over ssh, as
   `scripts/schema-deployed.sh` does: the migration, the `article` table,
   the unique index `article_link_idx` on `"linkId"`, the foreign key to
   `link` with `ON DELETE CASCADE`, and the free disk. Then write the
   counts before the run to `<scratch>/production-before.json`:

   ```sql
   BEGIN TRANSACTION READ ONLY;
   SELECT count(*) FROM link WHERE "deletedAt" IS NULL;
   SELECT count(*) FROM link
     WHERE "customAttributes" @> '{"goodlinks": {"source": "goodlinks"}}';
   SELECT count(*) FROM article;
   COMMIT;
   ```

2. Start GoodLinks with no window: `open -gj -a GoodLinks`. If it did
   not run before, quit it after the run.
3. Take the first fingerprint, in `packages/atode_cli`:
   `dart run tool/goodlinks_fingerprint.dart >| <scratch>/before.json`.
   It uses only `link search` and `highlight search`, and reads links by
   saved time with the import pager. It prints counts and SHA-256 values.
4. Run the dry run with no articles:
   `atode import goodlinks --dry-run --no-articles --json >| <scratch>/dry.json`.
   It records `read`, `toSend`, the skip counts, `highlights`, and
   `attributesBytes`. The dry run does not read the article text: that
   takes 3 to 4 hours, and the run reads it again.

### The run

1. `atode import goodlinks --yes --json --quiet >| <scratch>/run.json`,
   to the production profile. It sends the links, the GoodLinks data,
   and the article texts. Expect 4 to 6 hours: 3 to 4 hours are the
   `link content` calls.
2. Take the second fingerprint to `<scratch>/after.json`. It must be
   equal to the first one. A change means that GoodLinks changed during
   the run. Then check `modifiedAt` of the changed links, because the
   owner can use GoodLinks at the same time.
3. Run the same import again with `--restart`:
   `atode import goodlinks --restart --yes --json --quiet >| <scratch>/repeat.json`.
   `new` must be 0, every namespace value `unchanged`, and
   `articles.stored` 0.
4. Run the SQL of "Before the run" step 1 again. Write the counts to
   `<scratch>/production.json` as
   `{"liveLinks": N, "goodlinksNamespace": N, "articles": N}`. The live
   links that the account held before must still be there.

### Stop and resume

- To stop, press Ctrl-C. The import ends with exit code 130. It writes
  a checkpoint after each page that the server accepted: the links, the
  GoodLinks data, and the article texts of that page.
- To resume, run the same command again, with no `--restart`. It goes
  on from the checkpoint. It sends the last page again, and the server
  answers `unchanged` for each value that it has. Do not use
  `--restart` to resume: it reads from the first link again.
- A failure of GoodLinks or of the server after the retries ends the
  import with an error code on standard error. Check `mise run smoke` and
  that GoodLinks runs. Then resume.
- Stop and report to the coordinator, and do not resume, when:
  - the dry run fails, or reads a different link count than the
    fingerprint;
  - a gate is not met;
  - a GoodLinks subcommand other than `link search`, `highlight search`,
    and `link content` runs (GH41-AC23);
  - the import ends with `articles_unsupported`. Production lost the
    article store. Do not use `--no-articles` to go on;
  - the import says `The checkpoint of this import is for another
    server`. The profile changed.
- The owner can use GoodLinks during the run. The second fingerprint
  shows the changes. If GoodLinks caches new article text between the
  run and the second run, the second run stores it and the evidence
  check fails. Then run the second run again, and record both results.

### Evidence

`evidence/cli-v<version>/goodlinks-run.md` holds: the two fingerprints,
the dry-run counts, the run counts with the article counts (with
the links whose article GoodLinks did not answer), the
second-run counts, and the production counts. It holds no ID, title,
URL, tag, or text. The scratch files are deleted after the run.

`scripts/goodlinks_run_evidence.py` writes the table from the six
scratch files:

```sh
scripts/goodlinks_run_evidence.py --before before.json --dry-run dry.json \
  --run run.json --after after.json --repeat repeat.json \
  --production production.json
```

It copies only named counts, never an ID, a time, or the text of a
warning. It exits 1 when the fingerprints differ, a step did not
finish, the run has no article counts, or the second run changed a
value, stored a new link, or stored an article text.

```gherkin
Scenario: GH41-AC48 The run evidence checks the article text
  Given the six scratch files of the real run
  When the run has no article counts, or the second run stored an article text
  Then goodlinks_run_evidence.py exits 1 and names the failed check
  And the table has the article counts of the run, the second run, and production
```

### What was done (2026-12-18 to 2026-12-20)

The run did not follow the plan to the end. The evidence is
`evidence/cli-v0.8.2/goodlinks-run.md`, counts only.

1. Steps 1 to 5 ran as planned. Step 4 read 142,025 links and stored
   140,609 new links. It counted 80,200 stored articles, and production
   has 79,382 (see the evidence). The step 5 fingerprint found
   that the pager left out 6,456 links, and cli 0.8.2 fixed it
   (GH41-AC50).
2. Step 6, run 1 (`--restart --articles-for-new-links`) stopped after 3
   pages on a SIGINT from the coordinator, with 1,218 new links. Each
   `goodlinks` call opens the GoodLinks app on the owner's screen, and the
   owner did not want that for longer.
3. The coordinator imported the remaining 4,710 links from the owner's
   GoodLinks JSON export, with the same cli 0.8.2 binary,
   `--restart --no-articles`, and a stand-in for `--goodlinks-bin`. These
   links have no article text and no highlights, and the export fields
   only (#114).
4. The second `--restart` run was not done, so
   `scripts/goodlinks_run_evidence.py` was not used. GH41-AC48 is not
   met by a real run: only its unit tests pass.
5. Instead, an offline check compared the export with production by
   normalized URL: 0 of the 146,949 http links of the export are missing
   in Atode. Tags, favorite, saved time, and read time were not compared.

A supported import of the export file is #115.


## Risks

- **Backup size (step 3).** Each backup is a complete folder (GH-71), so
  each holds all articles: about 1 GB for this library. Seven kept
  backups hold about 7 GB in iCloud Drive. A shared article folder for
  all backups would hold about 1 GB, but a backup is then not one
  folder. This is a decision for the owner, because the iCloud plan
  costs money. Until the owner decides, step 3c follows the GH-71
  format: `articles/` in each backup.
- **Article endpoint missing (step 3).** The CLI with article text
  against a server without the `article` endpoint fails at the first
  page with articles. So the server release goes first (Decision 17),
  and `--no-articles` imports with an older server.
- **Import time (step 3).** `link content` adds about 3 to 4 hours to an
  import of 142,025 links, and a repeat run reads every text again.
  `--no-articles` gives the old time.
- **Migration of step 3.** It makes a new `definition.sql` from the
  model. Copy the `customAttributes` lines of Decision 5 into it by
  hand. GH41-AC8 and GH41-AC26 fail when they are missing.
- **Local copy size.** About 1 KiB more for each GoodLinks link in the
  local copy of each client (about 150 MB for 148,120 links). The mobile
  app keeps the full list. The Chrome extension from 0.13.0 reads from
  the server and keeps no full list. A later change can keep only some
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
