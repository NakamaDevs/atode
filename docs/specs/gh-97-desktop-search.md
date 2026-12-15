# GH-97 spec: search and filter all links in the desktop app

Issue: [#97](https://github.com/NakamaDevs/atode/issues/97).
Builds on [gh-41-goodlinks-full-data.md](gh-41-goodlinks-full-data.md)
(`customAttributes`, the article table) and
[gh-77-scale.md](gh-77-scale.md) (`link.search`, the page cursor).

## Goal

A person with 150,000 links finds any link in the desktop app by its
text and by its metadata. The server does the search and the filters,
one page at a time. A new `customAttributes` field works as a filter
with no code change.

## Decisions

1. **One new endpoint call, `link.find`.** It takes a `LinkQuery`, a
   limit, and a cursor, and gives a `LinkStatePage`, as `link.search`
   does. The order is the order of the list: newest `savedAt` first, then
   `normalizedUrl`. The cursor is the place cursor of GH77-AC31, so
   `link.recent`, `link.search`, and `link.find` share one cursor form.
   The limit is 1 to 100. `link.search` and `link.recent` do not change.
2. **The states of `link.find` keep `customAttributes`.** The details
   pane shows the note and the highlights. A page of 100 links with
   1 KiB of attributes each is about 100 KB.
3. **`LinkQuery`.** Each field is optional. An empty query takes each
   live link. Each given field must match (AND).
   - `text`: words. Each word must be in the link or in its article
     text (see Decision 4).
   - `archived` (`bool?`) and `read` (`bool?`): null takes both.
   - `tags`: the link has each of these tags.
   - `hasHighlights` (`bool?`): the link has at least one highlight that
     is not deleted, in any namespace.
   - `hasArticle` (`bool?`): the link has article text on the server.
   - `source`: a `LinkSource` name, for example `goodLinks`.
   - `savedFrom` and `savedBefore`: `savedFrom <= savedAt < savedBefore`.
   - `attributes`: the JSON text of an object. The link matches when its
     `customAttributes` contains it (`@>`). For example
     `{"goodlinks": {"fields": {"author": "Ada"}}}`. The GIN index
     `link_custom_attributes_idx` (`jsonb_path_ops`) serves this filter.
4. **Text search is a full-text search with word prefixes.**
   - Postgres reads the text with the `simple` configuration: no stop
     words, no stemming, any language. Each run of characters that are not
     letters or digits separates words, in the text and in the query.
   - A query word matches each word of the text that starts with it, in
     any letter case. `trai` finds "trains". `ain` does not find
     "trains". This is a change from the substring rule of
     `link.search`; the substring rule cannot use an index.
   - The link text is: the title, the URL, the tags, and from each
     namespace of `customAttributes` the `fields.summary`, the `note`, and
     the `content` and the `note` of each highlight. A deleted highlight
     has no `content`, so it is not found.
   - The article text is the first 100,000 characters of the Markdown. A
     `tsvector` has a limit of 1 MiB, and an article can have 1 MiB of
     text. An article is about 10 to 14 KB, so the limit rarely applies.
   - Each word must be in the link text or in the article text. Two
     words can come from the two texts.
   - A query has at most 200 characters and at most 16 words.
5. **Two expression indexes, made by hand in the migration**, as #41 made
   `link_custom_attributes_idx`:
   - An `IMMUTABLE` SQL function `atode_link_search(title, url, tags,
     "customAttributes")` gives the `tsvector` of the link text.
   - `link_search_idx`: GIN on `atode_link_search(…)` of `link`.
   - `article_search_idx`: GIN on
     `to_tsvector('simple', left(markdown, 100000))` of `article`.
   - The query uses the same expressions, so Postgres can use the
     indexes. Serverpod logs a "Missing Index" warning for each at start,
     as for `link_custom_attributes_idx`. That is expected.
6. **The desktop app.**
   - When the app is signed in, a search or a filter asks `link.find`.
     The search field and a filter panel make the query. "Show more"
     reads the next page.
   - The list with no search and no filter comes from the local copy, as
     before, with the Unread, Read, and Archived tabs.
   - A result shows the local copy of its link when the app has one, and
     the tab applies to that copy. So a change that waits for the next
     sync shows at once.
   - When the app is not signed in, or the server does not answer, the
     list comes from the local copy, as before: the title and the URL
     search, and the Unread, Read, and Archived tabs. The other filters
     are off, and the status line says why.
   - The app keeps the last query in its settings and uses it again at
     the next start.
   - The filter panel has: tags, has highlights, has article text,
     source, the saved date range, and one attribute filter. The
     attribute filter is a path and a value, for example
     `goodlinks.fields.author` and `Ada`. A value that is valid JSON
     (a number, `true`, `false`, `null`, a quoted string) is that JSON
     value. Any other value is a string.
7. **Deploy.** The server part can go to `main`. It deploys only after
   the GoodLinks import freeze ends, in the order the coordinator sets.
   The desktop app needs the new server: before that deploy, `link.find`
   is not there, so the desktop app uses the local copy (Decision 6).
8. **Measure** with 150,000 synthetic links on a local server: the time
   of a text search and of each filter, with `EXPLAIN (ANALYZE)`, and the
   index that each plan uses. The numbers go in
   `docs/research/2026-12-15-load-150k-links.md`.

## Steps

1. Server: `LinkQuery`, `link.find`, the migration. Integration tests.
2. Desktop app: the query, the filter panel, the pages, the local copy,
   the kept query. Widget and controller tests.
3. The measurement with 150,000 links.
4. `e2e:deployed` checks `link.find` on the deployed server (AC22 to
   AC24).

## Acceptance criteria

```gherkin
Scenario: GH97-AC1 A text word finds a link by each of its texts
  Given links whose title, URL, tag, summary, note, highlight, highlight note, or article text holds the word "zephyr"
  And a link that does not hold it
  When link.find runs with the text "zephyr"
  Then the page holds each link that holds the word, and not the other link
```

```gherkin
Scenario: GH97-AC2 A word matches the start of a word in any letter case
  Given a link with the title "Night Trains across Europe"
  When link.find runs with the text "TRAI"
  Then the page holds the link
  And link.find with the text "ains" does not hold it
```

```gherkin
Scenario: GH97-AC3 Each word must match, in the link text or in the article text
  Given a link with the title "Tide pools" and an article that holds "starfish"
  When link.find runs with the text "tide starfish"
  Then the page holds the link
  And link.find with the text "tide octopus" does not hold it
```

```gherkin
Scenario: GH97-AC4 A deleted highlight is not found
  Given a link whose only highlight with the word "zephyr" is deleted
  When link.find runs with the text "zephyr"
  Then the page does not hold the link
```

```gherkin
Scenario: GH97-AC5 The state filters
  Given links that are unread, read, and archived
  When link.find runs with archived false and read true
  Then the page holds only the read links that are not archived
```

```gherkin
Scenario: GH97-AC6 The tag, highlight, article, and source filters
  Given links with and without the tag "travel", highlights, article text, and the source goodLinks
  When link.find runs with each of these filters
  Then the page holds only the links that match the filter
```

```gherkin
Scenario: GH97-AC7 The saved date range
  Given links saved on 1, 2, and 3 December
  When link.find runs with savedFrom 2 December and savedBefore 3 December
  Then the page holds only the link saved on 2 December
```

```gherkin
Scenario: GH97-AC8 A filter on any customAttributes key
  Given a link whose customAttributes has {"goodlinks": {"fields": {"author": "Ada", "wordCount": 1200}}}
  When link.find runs with the attributes {"goodlinks": {"fields": {"author": "Ada"}}}
  Then the page holds the link
  And the attributes {"goodlinks": {"fields": {"wordCount": 1200}}} find it too
  And the attributes {"goodlinks": {"fields": {"author": "Bob"}}} do not find it
```

```gherkin
Scenario: GH97-AC9 The filters combine
  Given links that match some of the filters
  When link.find runs with a text, a tag, and an attributes filter
  Then the page holds only the links that match all three
```

```gherkin
Scenario: GH97-AC10 Pages in the order of the list
  Given 7 links that match a query
  When link.find runs with the limit 3 and then with each cursor it gives
  Then the pages hold the 7 links once each, newest savedAt first
  And the last page has no cursor
```

```gherkin
Scenario: GH97-AC11 The answer keeps customAttributes
  Given a link with a note
  When link.find gives the link
  Then its state has the customAttributes with the note
```

```gherkin
Scenario: GH97-AC12 The server refuses a query that is not valid
  Given a limit of 0 or 101, a bad cursor, a text of 201 characters or 17 words, an unknown source, attributes that are not a JSON object, or savedBefore not after savedFrom
  When link.find runs with it
  Then the server answers InvalidListRequest
```

```gherkin
Scenario: GH97-AC13 Only the links of the account
  Given a link of another account that matches the query
  When link.find runs
  Then the page does not hold it
```

```gherkin
Scenario: GH97-AC14 The migration makes the search indexes
  Given a database after the migrations
  When the test reads the indexes and the plans
  Then link_search_idx and article_search_idx are GIN indexes
  And EXPLAIN of a text query with enable_seqscan off shows both indexes
  And EXPLAIN of an attributes query with enable_seqscan off shows link_custom_attributes_idx
```

```gherkin
Scenario: GH97-AC15 The desktop app finds links on the server
  Given a signed-in desktop app
  When the person types a search and sets filters
  Then the app asks link.find with that query
  And the list shows the links of the answer
```

```gherkin
Scenario: GH97-AC16 The desktop app shows more pages
  Given an answer with a cursor
  When the person clicks "Show more"
  Then the app asks link.find with that cursor
  And the list adds the links of the next page
```

```gherkin
Scenario: GH97-AC17 The desktop app uses the local copy without the server
  Given a desktop app that is not signed in, or a server that does not answer
  When the person searches
  Then the list comes from the local copy with the title and URL search and the tab
  And the status line says that the other filters need the server
```

```gherkin
Scenario: GH97-AC18 The desktop app keeps the last query
  Given a person who set a search and filters
  When the app starts again
  Then the search field and the filters have the same values
```

```gherkin
Scenario: GH97-AC19 The attribute filter of the desktop app
  Given the path "goodlinks.fields.wordCount" and the value "1200"
  When the app makes the query
  Then the attributes are {"goodlinks": {"fields": {"wordCount": 1200}}}
  And the value "Ada" gives the string "Ada"
```

```gherkin
Scenario: GH97-AC21 A change that waits for sync shows in the results
  Given a signed-in desktop app with a search result that the server gives as unread
  And the person marked that link as read, and no sync ran yet
  When the app shows the results on the Unread tab
  Then the list does not hold the link
```

```gherkin
Scenario: GH97-AC20 The time of a search with 150,000 links
  Given 150,000 synthetic links on a local server
  When the measurement runs a text search and each filter
  Then the research note has the time and the plan of each
  And the plan of the text search uses link_search_idx
```

The deployed server has the links of the owner, so its check uses only the
synthetic test account of `e2e:deployed` (`atode-e2e-deployed`). The
scale times stay from AC20.

```gherkin
Scenario: GH97-AC22 The deployed check seeds synthetic links in the test account only
  Given the deployed E2E run made its test account
  When the find check seeds its links
  Then each row of the seed SQL names the test account and its client
  And each link URL is on find-check.example
```

```gherkin
Scenario: GH97-AC23 The deployed check runs each search and filter
  Given the seeded links on the deployed server
  When the find check calls link.find through AtodeService.findLinks
  Then each text search and each filter gives its expected count
  And a page of one link at a time gives the same links
  And the output has counts and times only
```

```gherkin
Scenario: GH97-AC24 A failed find check fails the deployed run
  Given the deployed E2E run passed
  When the find check fails
  Then e2e:deployed fails
  And the cleanup still deletes the test account and its links
```

## Tests

- `packages/atode_server/test/integration/link_find_test.dart`: AC1 to
  AC14.
- `apps/desktop/test/search_test.dart`: AC15 to AC19 and AC21.
- AC20: `mise run load:links` and the `EXPLAIN` output, in the research
  note.
- `packages/atode_cli/test/find_check_test.dart`: AC22, and that a wrong
  count of AC23 fails, with a fake `find` call.
- `scripts/test_e2e_deployed.py`: AC22 to AC24 for `e2e-deployed.sh`.
- AC23 on the deployed server: `mise run e2e:find:deployed`, which runs
  only this check, or `mise run e2e:deployed`.
