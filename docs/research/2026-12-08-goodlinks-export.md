# Getting links out of GoodLinks and into Atode

Date: 2026-12-08. Issue: #32. Question: how does GoodLinks store links, and
what is the best way to import a full library into Atode?

Short answer: use the official `goodlinks` CLI that ships inside GoodLinks for
macOS 4.1. Read the library with `goodlinks link search`, page by date, and
send batches of 100 to the `save` endpoint that the server already has. Do
not read the private SQLite store. The owner's library has 148,120 links.
They need about 90 MB in Postgres, so the 18 GB of free disk on `atode-hdd`
is not a limit for link metadata. Article text and images are a different
size class, and Atode does not store them today.

Each claim has a source ID (see [Sources](#sources)) and a confidence level:
**high** (a primary source says it, or we measured it), **medium** (a primary
source suggests it, or we measured a sample), **low** (our estimate).

## How we tested

- GoodLinks for macOS 4.1.2 (build 2473), Premium, API access on. [S1]
- Only read commands: `--help`, `link search`, `link list`,
  `link content --auto-download false`, `list`, `tag`, and
  `highlight search`. We did not run
  `link add`, `link edit`, `link delete`, `highlight edit`, or
  `mcp-server`, and we changed no GoodLinks setting.
- All output stayed in the session scratchpad, and we deleted it after the
  analysis. This note has counts, sizes, and field names only. It has no link, title, URL, or article text from the
  owner's library. The sample below is synthetic.

## 1. Where GoodLinks keeps its data

| Claim | Source | Confidence |
|---|---|---|
| Links sync across iOS and macOS through iCloud. The help page says nothing more about the format. | S4 | high |
| Since version 3 (Premium), each article and, if you choose, its images are saved as a permanent copy in iCloud. | S3 | high |
| On this Mac, the library is one SQLite file, `~/Library/Group Containers/group.com.ngocluu.goodlinks/Data/data.sqlite`, about 2.8 GB. | S1 (file listing) | high |
| The app container holds cached article files (`Application Support/articles`, about 1.1 GB) and WebKit data (about 1.4 GB). | S1 (file listing) | high |
| The SQLite schema is private. GoodLinks documents no store format, and it can change in any release. | S2, S3 | medium |

We did not open `data.sqlite`. Reading it is not necessary, and the CLI
gives the same fields through a supported interface.

### Fields

The CLI and the HTTP API return the same link object. [S2, S1]

| Field | Type | Present in the owner's library (148,120 links) |
|---|---|---|
| `id` | string, 32 hex characters | all |
| `url` | string | all |
| `deeplink` | string, `goodlinks://` | all |
| `title` | string or null | 140,474 |
| `summary` | string or null, at most 400 characters | 90,569 |
| `author` | string or null | 68,285 |
| `tags` | array of strings or null; a tag can be a path such as `a/b` | 9,431 (1,172 distinct tags) |
| `wordCount` | integer or null | 80,209 |
| `starred` | boolean | all |
| `highlighted` | boolean | all |
| `addedAt` | ISO-8601 UTC, seconds | all |
| `modifiedAt` | ISO-8601 UTC, seconds | all |
| `readAt` | ISO-8601 UTC or null | 20,568 |

A null field is left out of the JSON, so a link can have only five keys.
[S1, high]

A highlight has `id`, `deeplink`, `linkID`, `content`, `markdownContent`,
`note`, and `createdAt`. [S2, high]

Not in the API: lists other than the six built-in ones, reading position, and
an archived state. GoodLinks has no archive; a link is read or unread. [S2,
medium]

## 2. Official exports

| Way out | What it gives | Source | Confidence |
|---|---|---|---|
| Whole-library export to JSON, CSV, or HTML bookmarks | Not offered. No help page, FAQ entry, or release note mentions one. | S3, S5, S6 | medium |
| Import | GoodLinks imports from Pocket, Instapaper, Pinboard, Raindrop, Matter, Readwise, Omnivore, and browser bookmarks. Import only, not export. | S6 | high |
| One article | PDF, plain text, or Markdown from the share menu | S7 | high |
| Highlights of one link | Markdown with a template from settings; also a Shortcuts action (2.2) | S3, S2 | high |
| `goodlinks` CLI (4.1, macOS) | Every link field, article content, tags, lists, highlights, as JSON | S1, S8 | high |
| Local HTTP API (3.2, macOS) | The same data as the CLI, at `http://localhost:9428/api/v1`, with a bearer token | S2 | high |
| MCP server (4.1, macOS) | The same library, as tools for an AI assistant, over stdio | S9 | high |

## 3. Other ways out, and how stable they are

| Way | Supported | Use for import |
|---|---|---|
| CLI | Yes, documented. JSON output. Needs GoodLinks for macOS running and Settings → API on. | **Recommended.** |
| HTTP API | Yes, documented. Needs the token from Settings → API. | Good fallback. Same data, but the importer must store a token. |
| MCP server | Yes, documented. The page lists no tool names, only example prompts. | No. It is made for an assistant, and a model in the loop adds cost and errors for a bulk copy. |
| URL scheme | Yes. Only `pick` returns data, for one link at a time. | No. |
| Shortcuts | Yes. "Export Highlights" only. | No. |
| Read `data.sqlite` | No. Private format. | No. The schema can change in any release, and the file holds the full private library of a running app. |

Sources: S1, S2, S8, S9, S10. Confidence: high for "supported", medium for
the MCP judgment (the tool list is not published).

The HTTP API answers question 12 of the issue: yes, Settings → API is a local
HTTP server. The CLI is a client of it: the CLI error says "Unable to reach the
GoodLinks API", and both CLI and MCP pages ask for API access to be on. [S1,
S8, S9, medium]

## 4. What we measured with the CLI

The full read-only pass over the owner's library:

| Measure | Value | Confidence |
|---|---|---|
| Links | 148,120, each with a unique `id` | high |
| JSON per link (metadata only) | 501 bytes on average, 71 MB for the library | high |
| URL length | average 82, 99th percentile 161, longest 4,192 characters; 4 URLs are longer than 2,000 | high |
| Distinct tags | 1,172 in the links; `goodlinks tag` lists 1,173; 1 tag is a path (`a/b`); at most 25 tags on one link | high |
| Lists | `goodlinks list` returns the 6 built-in lists, each with `id` and `name` | high |
| Read links | 20,568 | high |
| Starred links | 0 (also 0 from `link list starred --include-read`) | high |
| Highlights | 0 (`highlight search` returns none) | high |
| URLs that are not http or https | 55 | high |
| URLs that differ only in case, a trailing `/`, or a fragment | 1,456 (Atode normalization can merge more) | medium |
| `addedAt` before 2000 (a bad date in the source) | 2 | high |
| Most links with the same `addedAt` second | 2,083 (bulk imports in 2012) | high |
| Links added per year | from 2010; 9,000 to 18,000 a year from 2017 to 2024 | high |
| Time for one 250-link page | 3 to 5 s near the start; 8 s on average with date paging; longest 55 s | high |
| Time to read the library | about 80 minutes of GoodLinks time (593 pages of 250) | medium |

The owner has no starred links and no highlights, so we could not test the
`starred` to `favorite` mapping or highlight reads on real data. Tests must
cover them with synthetic data.

### Paging: use dates, not offsets

`--limit` takes 1 to 1,000. `--offset` works, but GoodLinks slows down as the
offset grows. A 1,000-link page timed out at the third page. With 250-link
pages, the request at offset 38,750 took 61 s, and the CLI stopped with
"Unable to reach the GoodLinks API". At offset 0 the same request took a few
seconds. [S1, high]

Paging by date works at any depth:

1. `goodlinks link search --sort oldest-saved --limit 250`
2. Take `addedAt` of the last link. Subtract one second.
3. `goodlinks link search --sort oldest-saved --added-after <that time> --limit 250`
4. Drop links whose `id` you already have. Repeat while `hasMore` is true.

The one-second overlap is needed because `--added-after` is strict, and
`addedAt` has one-second resolution, so two links can share a time. With date
paging, the pass read links 38,751 to 148,120 in 438 pages. [S1, high]

Date paging alone fails when more than 250 links share one second: every page
starts at the same second and returns the same links. The owner's library has
five such seconds in 2012, the largest with 2,083 links. We read that part
with offsets. The importer must detect a page in which every link has the
same `addedAt`. Then it reads that second with
`--added-after <T minus 1 s> --added-before <T plus 1 s>` and small offsets,
and goes on from `T`. We did not test that exact query. [S1, medium]

A failed request must be retried with a pause. In the pass, 27 requests
failed with "Unable to reach the GoodLinks API", after about 60 s. The same
query passed later, sometimes in 7 s, so the cause is a slow answer from
GoodLinks, not a bad link. Once, 5 tries in a row failed at one cursor. With
up to 10 tries and a 15 s pause, the pass finished. [S1, high]

### Article content

`goodlinks link content <id> --format markdown --auto-download false` returns
only what GoodLinks has cached, and does not fetch the page. In a random
sample of 60 links, 30 had cached content and 30 returned "Not Found". The
Markdown of a cached article was 3.8 KB on average (median 2.8 KB, largest
11.3 KB). We did not measure HTML or images. [S1, medium: a small sample]

## 5. Mapping GoodLinks to Atode

The Atode link today is `url`, `normalizedUrl`, `title`, `savedAt`, `tags`,
`favorite`, `readAt`, `archivedAt`, and `source`, with change times for M11
sync. `LinkSource.goodLinks` already exists. [S11, high]

| GoodLinks | Atode | Notes |
|---|---|---|
| `url` | `url`, `normalizedUrl` | atode_core rejects a URL that is not http or https. The importer skips and counts those. |
| `title` | `title` | Null becomes `""`. |
| `addedAt` | `savedAt` | Keep the original time. Report a time before 2000 as suspect, but import it. |
| `readAt` | `readAt` | Direct. |
| `starred` | `favorite` | Direct. |
| `tags` | `tags` | Direct. atode_core trims and removes duplicate tags. A path tag such as `a/b` stays one string. |
| — | `archivedAt` | Always null. GoodLinks has no archive. |
| — | `source` | `goodLinks`. |
| `summary`, `author`, `wordCount` | none | Needs new fields. Not needed for v1. |
| highlights | none | Needs a new table. Not needed for v1. |
| article content | none | Atode stores no article text. See [storage](#7-storage). |
| `id`, `deeplink`, `modifiedAt` | none | The importer keeps `id` only in its local checkpoint. |

Today the server can keep URL, title, saved time, read time, favorite, and
tags. That covers every field that Atode shows. [S11, high]

## 6. Import design

**The server needs no new endpoint for v1.** `LinkEndpoint.save` takes up to
100 links, keeps `savedAt`, `readAt`, `tags`, and `favorite` from the request
for a new link, and sets each change time to `savedAt`. A link whose
normalized URL is already stored comes back with `created: false` and is not
changed. A deleted link stays deleted unless the import's `savedAt` is after
the delete (M11-AC13). [S11, high]

That makes the import safe to repeat: sending a batch again changes nothing.
Two limits shape the client:

- One bad link fails the whole batch (`InvalidSaveRequest`). The importer
  must check each link with atode_core first, and skip the bad ones.
- M9 allows 300 requests in 60 s for each token. [S12, high] The owner's
  148,120 links are 1,482 save calls, so the import needs at least five
  minutes of rate-limit budget. The GoodLinks side is slower: about 80
  minutes for 593 pages of 250. The importer must slow down on a 429 answer
  and try again.

**Where the importer runs.** GoodLinks must run on the same Mac, so the
importer is a Mac client. The plan:

- A Dart CLI command, `atode import goodlinks`, in the CLI app (milestone
  CLI v1). It calls `goodlinks` with `Process.run`, reads JSON, maps each link
  with atode_core, and sends batches of 100 with `atode_client` and the
  account's API token.
- It keeps a checkpoint file with the last `addedAt` and the IDs at that time.
  After a failure, it starts again from the checkpoint. Because the server
  ignores duplicates, a repeat batch is harmless.
- It has `--dry-run`, which reads and maps but sends nothing, and prints the
  counts: read, skipped (and why), new, already stored.
- The desktop app (#30) and the Alfred workflow (#28) can call the same
  library code later. They are not needed for the first import.

The CLI is better than the HTTP API for this, because the CLI needs no token
from GoodLinks. The importer would otherwise have to store one more secret.
[S1, S2, medium: a design judgment]

## 7. Storage

### Metadata

We made 50,000 synthetic rows in the current `link` table, with both indexes,
in a local Postgres 18. Each row had a 74-character URL, a 51-character
title, and tags on one third of the rows. (The full library averages 82 and
57 characters, so add about 30 bytes.) Table and indexes together used
**602 bytes per link**. [S1, high]

| Links | Postgres (metadata) |
|---|---|
| 1,000 | about 0.6 MB |
| 10,000 | about 6 MB |
| 50,000 | about 30 MB |
| 148,120 (the owner's library) | about 90 MB |

Add the same again for a `pg_dump` backup kept on the VM, and some room for
the M11 change feed. Even at 3 times these numbers, the owner's library uses
under 300 MB. [S1, medium]

### Article text and images (not stored today)

If Atode later keeps article text, the cost per link is the Markdown size
above, about 3.8 KB of Markdown. At that size, 1,000 articles need about
4 MB, 10,000 need about 38 MB, and 50,000 need about 190 MB. All 148,120 of
the owner's links would need about 560 MB, but only about half have cached
text today. HTML is larger than Markdown. GoodLinks itself uses about 1.1 GB
for cached articles and 1.4 GB for WebKit data on this Mac. Images are the largest part, and we did not
measure them alone. [S1, medium for text, low for images]

### `atode-hdd` capacity

The VM has a 25 GB disk, with 18 GB free on 2026-12-08 (owner's numbers,
issue #32). Link metadata cannot fill it: 18 GB is room for many millions of
links. Markdown article text is about 275,000 articles for each GB, so it
does not fill the disk either. The limit comes from images and from backups
that stay on the VM, not from links or text.

| Option | Price | Source | Confidence |
|---|---|---|---|
| exe.dev extra disk | $0.08 per GiB per month, billed on average use, not on size | S13 | high |
| exe.dev included disk | Personal: 100 GB for the 2 vCPU plan ($15/month), shared by all VMs in the account | S14 | high |
| exe.dev resize | `ssh exe.dev resize <vm> --disk=<size>`, then `sudo resize2fs "$(findmnt -no SOURCE /)"`; "Disks only grow"; no restart in their test | S15 | high |
| Cloudflare R2 Standard | $0.015 per GB-month; Class A $4.50 and Class B $0.36 per million requests; egress free | S16 | high |
| Cloudflare R2 free tier | 10 GB-month, 1 million Class A, 10 million Class B each month | S16 | high |

The 25 GB disk is under the 100 GB that the Personal plan includes, so a
resize up to the included amount may cost nothing more. We could not confirm
how the allowance applies to `atode-hdd`. Ask exe.dev billing before a resize.
[S14, low]

Recommendation: keep metadata in Postgres on the VM. Do not store article text
or images in v1. If we add them later, put them in R2, and keep only the key
in Postgres. Move backups off the VM in any case: a backup on the same disk
does not survive the loss of the VM, and it doubles the disk use.

## 8. Quotas

Yes, set a per-account link quota, even with the allowlist. The allowlist
limits who can sign in. It does not stop one client with a bug from saving
the same import many times with new URLs, or a stolen token from filling the
disk. The M9 rate limits slow that down, but 300 requests of 100 links a
minute is 1.8 million links an hour.

Suggested start: 250,000 live links for each account, set by an environment
variable, with a clear error when the limit is reached. That is room for the
owner's 148,120 links plus years of growth, and about 150 MB of Postgres. A
lower default would block the owner's own import.
[S1, S12, low: a judgment]

## 9. Privacy

An export is a person's full reading history.

- The importer streams: it reads one page, sends it, and keeps only the
  checkpoint (a time and a list of GoodLinks IDs), not the links.
- A debug dump, if any, goes to a temporary folder and is deleted at the end.
  It is never written to the repository.
- Tests use a small synthetic sample, such as the one below. Never the owner's
  data.
- The server stores only the mapped fields. It drops `summary`, `author`,
  highlights, and article text.

Synthetic sample, in the CLI's output shape:

```json
{
  "data": [
    {
      "id": "0f1e2d3c4b5a69788796a5b4c3d2e1f0",
      "deeplink": "goodlinks://x-callback-url/open?id=0f1e2d3c4b5a69788796a5b4c3d2e1f0",
      "url": "https://example.com/articles/one",
      "title": "Example article one",
      "summary": "A short summary.",
      "tags": ["reading", "dev/dart"],
      "wordCount": 1200,
      "starred": true,
      "highlighted": false,
      "addedAt": "2024-03-01T10:00:00Z",
      "modifiedAt": "2024-03-02T09:00:00Z",
      "readAt": "2024-03-02T09:00:00Z"
    },
    {
      "id": "a1b2c3d4e5f60718293a4b5c6d7e8f90",
      "deeplink": "goodlinks://x-callback-url/open?id=a1b2c3d4e5f60718293a4b5c6d7e8f90",
      "url": "https://example.org/two",
      "starred": false,
      "highlighted": false,
      "addedAt": "2024-03-01T10:00:00Z",
      "modifiedAt": "2024-03-01T10:00:00Z"
    }
  ],
  "hasMore": false
}
```

The `deeplink` value above is illustrative. The CLI gives a `goodlinks://`
URL; we did not record its exact form.

## Follow-up issues

| Issue | Milestone | What |
|---|---|---|
| #39 | CLI v1 | `atode import goodlinks` in the Dart CLI (#34): date paging, retries, same-second handling, checkpoint, dry run, batches of 100 to `save`. Spec first. |
| #40 | Server v1 | A per-account link limit (default 250,000 live links) with a clear error. |
| #41 | Server v1 | Owner decision: keep `summary`, `author`, `wordCount`, highlights, or article text? If text, in R2. |

No new server endpoint is needed for the v1 import. See [import design](#6-import-design).

## Sources

| ID | Source | Type |
|---|---|---|
| S1 | Local test on 2026-12-08: `goodlinks --help` and subcommand help, a read-only `link search` pass, `link content --auto-download false` sample, file sizes, Postgres 18 test with synthetic rows | measured |
| S2 | [GoodLinks API](https://goodlinks.app/api/) | vendor docs |
| S3 | [GoodLinks release notes](https://goodlinks.app/releases/) (3.2, 3, 4, 4.1) | vendor docs |
| S4 | [iCloud Sync](https://goodlinks.app/help/icloud-sync/) | vendor docs |
| S5 | [GoodLinks help index](https://goodlinks.app/help/) | vendor docs |
| S6 | [GoodLinks FAQ](https://goodlinks.app/help/faq/) | vendor docs |
| S7 | [GoodLinks home page](https://goodlinks.app/) | vendor docs |
| S8 | [GoodLinks CLI](https://goodlinks.app/help/cli/) | vendor docs |
| S9 | [MCP Server](https://goodlinks.app/help/mcp-server/) | vendor docs |
| S10 | [URL Scheme](https://goodlinks.app/url-scheme/) | vendor docs |
| S11 | Atode `origin/main`: `link_row.spy.yaml`, `link_endpoint.dart`, `postgres_link_store.dart`, `atode_sync` `link_state.dart`, `atode_core` `link.dart` | code |
| S12 | Atode `docs/specs/m9-rate-limiting.md` | spec |
| S13 | [exe.dev plan comparison](https://exe.dev/pricing/compare), [usage billing](https://exe.dev/docs/billing/usage) | vendor docs |
| S14 | [exe.dev Personal billing](https://exe.dev/docs/billing/personal) | vendor docs |
| S15 | [exe.dev Immich guide](https://exe.dev/deploy/immich) (disk resize example) | vendor docs |
| S16 | [Cloudflare R2 pricing](https://developers.cloudflare.com/r2/pricing/) | vendor docs |
