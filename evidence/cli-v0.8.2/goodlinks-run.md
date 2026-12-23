# GoodLinks real run (GH41-AC25, GH41-AC48)

The real import of the GoodLinks library into the production account
([#41](https://github.com/NakamaDevs/atode/issues/41), spec
`docs/specs/gh-41-goodlinks-full-data.md`, "Real read-only run plan").
This file holds counts and hashes only: no ID, URL, title, tag, or text.
The plan changed during the run. The section "What was done" gives the
real steps, and "What this does not prove" gives the limits.

## Result

The import is complete for links. Each http link of the owner's GoodLinks
export is in Atode, under the same normalized URL. The second
`--restart` run of the plan was not done, and
`scripts/goodlinks_run_evidence.py` was not used, because it needs the
file of that run.

| Check, read-only, 2026-12-20 | Count |
|---|---|
| Export items | 147,420 |
| Export items that are not http or https (not imported by design) | 56 |
| Export http items | 147,364 |
| Different normalized URLs of these items (`normalizeUrl` of `atode_core`) | 146,949 |
| Of these, not in Atode | 0 |
| Live links of the import account | 146,977 |
| Live links of the account that are not in the export | 28 |
| Links with the `goodlinks` namespace | 146,949 |
| Of these, made from the export (ID `json-export-<md5>`) | 4,710 |
| Articles | 79,382 |
| Articles of links made from the export | 0 |

The 28 links that only Atode has are the links of the account that are
not from GoodLinks: 21 from the Chrome extension and 7 saved by hand. One
more extension link has a GoodLinks URL, so it got the `goodlinks`
namespace and kept its own fields (owner decision 3).

## Binaries

- Step 4, pages 1 to 56: the released cli 0.8.0 (cli-v0.8.0 asset,
  checksum correct against `SHA256SUMS`).
- Step 4, pages 57 to 143: a local build of cli 0.8.1 from
  `b6ffebdd06bc8ad62f1ca79740ca1cc37193c85d`.
  Binary SHA-256 `57eae4c05e87fe6de6d01c516d492811c2dbeb492e211d5d5ee5fea7b26c4f2d`.
  cli 0.8.1 is not released, see `../cli-v0.8.1/NOTES.md`.
- Step 6 and the import of the rest: a local build of cli 0.8.2 from
  `3158a6a813d09f26cd36b6d7b6f35b523c2fe438`, with `git status` empty
  before and after the build.
  - Binary SHA-256 `097686774e55336224c04ba58b235a0bb66a073d060a57331a21eba1dc4e2cd7`.
  - Archive SHA-256 `9e85acba2af4d3f0b41e1385f8e9c5e0f38cf502c09918d0fc345a7cf923b00a`.
  cli 0.8.2 was not released. cli 0.9.0 (released 2026-12-23) has all of
  its changes, see `../cli-v0.9.0/NOTES.md`. The 0.9.0 binary was not used
  for this run.

## Before the run

| Production, read-only | Count |
|---|---|
| Live links | 34 |
| Links with the `goodlinks` namespace | 0 |
| Articles | 0 |

The schema check found the `article` table, the unique index
`article_link_idx` on `"linkId"`, and the foreign key to `link` with
`ON DELETE CASCADE`.

## Fingerprints (step 3 and step 5)

| Fingerprint | Links | Links hash | Highlights | Highlights hash |
|---|---|---|---|---|
| Before, old pager | 142,025 | SHA-256 `2a861b407080d19d6f2436d4f1529616d1044a04d3f18bf43b41224d2fd6e99a` | 0 | SHA-256 `4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945` |
| After, old pager (`b6ffebdd`) | 142,025 | SHA-256 `2a861b407080d19d6f2436d4f1529616d1044a04d3f18bf43b41224d2fd6e99a` | 0 | SHA-256 `4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945` |
| After, fixed pager (`3a6d154c`) | 148,481 | SHA-256 `856de2106749ef2f179578f6eb7c686d347b6c3dbae0be2eb6381838a0ea0c9e` | 0 | SHA-256 `4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945` |

The two old-pager fingerprints are equal, so GoodLinks did not change
during step 4. The old pager left out 6,456 links (GH41-AC50, see
`NOTES.md`). The fixed pager reads the 148,481 links that the GoodLinks
app shows.

## Dry run (step 3)

| Count | Value |
|---|---|
| pages | 143 |
| read | 142,025 |
| toSend | 141,997 |
| skipped notHttp / invalid | 28 / 0 |
| suspectDates | 2 |
| duplicateUrls | 1,387 |
| highlights | 0 |
| attributesBytes | 77,704,554 |

## What was done

### Step 4: the run (2026-12-18T16:59:33Z to 2026-12-19T12:37:01Z)

The run stopped two times when GoodLinks did not answer, and went on
from its checkpoint. The time includes about 6.3 hours of Mac sleep.

| Count | Value |
|---|---|
| pages | 143 |
| read | 142,025 |
| new / alreadyStored | 140,609 / 1,388 |
| skipped notHttp / invalid / refused | 28 / 0 / 0 |
| suspectDates | 2 |
| attributes updated | 141,997 |
| attributesBytes | 77,704,554 |
| articles found / stored / unchanged | 80,312 / 80,200 / 112 |
| articles none / tooLarge / unavailable / notFound | 61,642 / 43 / 0 / 0 |
| article bytes | 729,905,967 |
| retries goodlinks / server | 15 / 1 |
| serverCalls | 3,321 |
| warnings | 0 |

Server time, measured read-only from the write times of the rows: a
mean of 37 s for each page. The GoodLinks reads took most of the time:
a median of 166 s for each page with 0.8.0 and 216 s with 0.8.1.

### Step 6, run 1 (2026-12-20T01:16:08Z to 01:25:11Z), stopped

`--restart --articles-for-new-links`. The server reported 140,638 known
links at the start. The coordinator stopped the run with SIGINT after 3
saved pages, because each `goodlinks` call opens the GoodLinks app on
the owner's screen. Exit 130, end `interrupted`.

| Count | Value |
|---|---|
| pages | 3 |
| read | 3,275 |
| new / alreadyStored | 1,218 / 2,029 |
| skipped notHttp / invalid / refused | 28 / 0 / 0 |
| attributes updated / unchanged / notFound | 1,314 / 1,933 / 0 |
| articles found / none / unavailable | 0 / 1,220 / 0 |
| articles skippedKnown | 2,027 |
| retries goodlinks / server | 2 / 3 |
| serverCalls | 79 |
| warnings | 0 |

### The rest, from the export (about 2026-12-20T01:30Z)

The coordinator imported the remaining links from the owner's GoodLinks
JSON export (2026-12-18), with no `goodlinks` call:

- The same cli 0.8.2 binary, with `--restart --no-articles` and
  `--goodlinks-bin` set to a stand-in program.
- The stand-in answered `link search` with only the export links whose
  normalized URL the server did not have, `highlight search` with no
  highlights, and each other call with `Error: Not Found`.
- Each of these links has the ID `json-export-<md5 of the normalized URL>`
  and the fields that the export has, with dates in whole seconds.

| Count | Dry run | Run |
|---|---|---|
| pages | 4 | 4 |
| read | 4,710 | 4,710 |
| toSend / new | 4,710 | 4,710 |
| alreadyStored | | 0 |
| skipped notHttp / invalid / refused | 0 / 0 | 0 / 0 / 0 |
| attributes updated | | 4,710 |
| attributesBytes | 1,711,765 | 1,711,765 |
| retries goodlinks / server | 0 / 0 | 0 / 0 |
| serverCalls | 0 | 98 |
| warnings | 0 | 0 |

The run ended with exit 0 in 92 s.

## The export and the 148,481 links

The export has 147,420 items, 1,061 fewer than the 148,481 links of the
fixed pager. The cause is duplicate URLs. A read-only list of the
library by month (2026-12-18, `link search` only) gave 148,479 IDs with
147,418 different URLs. In GoodLinks, 691 URLs have more than one ID, and
together they add 1,061 IDs. The export writes one item for each URL. The
2 links saved at 1970-01-01T00:00:00Z are in the export and in the fixed
pager, but not in that list. So 148,481 − 1,061 = 147,420.

## What this does not prove

- **No repeat run.** The second `--restart` run was not done. So no run
  showed `new` 0, and no run compared the stored GoodLinks data or
  articles with GoodLinks again.
- **Field values not compared.** The check above compares normalized URLs
  only. Tags, favorite, saved time, and read time of the links were not
  compared with the export.
- **Links made from the export.** The 4,710 links have no article text
  and no highlights from GoodLinks. Their `customAttributes.goodlinks.fields`
  hold only the fields of the export: no GoodLinks ID, `author`,
  `wordCount`, `modifiedAt`, or other CLI field. Their ID is
  `json-export-<md5>`, not the GoodLinks ID.
- **Articles.** A link that had no cached article in step 4 (61,642
  links) was not asked again. The 43 articles over 1 MiB are not stored.
  No stored article was compared with GoodLinks again.
- **Article count.** Step 4 counted 80,200 stored and 112 unchanged
  articles, but production has 79,382. No article is on a deleted link or
  on a link without the `goodlinks` namespace. A probable cause is the
  1,388 links of step 4 whose normalized URL was already stored: a second
  GoodLinks ID with the same normalized URL replaces the article of the
  first, and the count shows a second stored article. This was not
  proven.
- **New counts.** The `new` counts of step 4, run 1, and the export
  import add up to 146,537. Production has 146,948 links with the source
  `goodLinks`. The difference of 411 is not explained by the outputs. The
  check by normalized URL above is the result that counts.

Follow-up work: #114 (article text and highlights of the 4,710
links) and #115 (an import of the GoodLinks JSON export with `--file`).
