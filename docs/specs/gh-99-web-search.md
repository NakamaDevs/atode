# GH-99 spec: search and filter all links in the web app

Issue: [#99](https://github.com/NakamaDevs/atode/issues/99).
Builds on [gh-97-desktop-search.md](gh-97-desktop-search.md) (`LinkQuery`,
`link.find`, the search indexes) and [m10-web-app.md](m10-web-app.md) (the
web app and its session cookie).
Release: server (a new account call) and web.

## Goal

A person signed in to the web app finds any of their links by text and by
metadata, with the search and the filters of #97. The search and the
filters are in the page address, so a person can share or bookmark a
search.

## Decisions

1. **A new account call, `account.findLinks`.** The web app has a session
   cookie and no API token (M10). `link.find` needs an API token (M8), so
   the web app cannot call it. `account.findLinks(query, limit, cursor)`
   takes the session cookie, as `account.recentLinks` does. It runs the
   checks and the store query of `link.find`, through one shared function.
   So the two calls give the same pages, the same cursors, and the same
   refusals. It does not take a client build: the web app and the server
   ship from one origin.
2. **Server compatibility.** The call is new; no other call changes. An
   older web app does not call it. A web app with this change on a server
   without the call gets an error from the server. So the web release
   waits for a server deploy that has `account.findLinks`. The server part
   goes to `main` during the freeze, but it deploys only after the freeze,
   with the #97 server part or after it.
3. **The list.** With no search and no filter, the saved-links view is as
   before: the newest links from `account.recentLinks`. A search or a
   filter shows the pages of `account.findLinks`, 50 links each, with
   "Show more". The archive view of #69 does not change.
4. **The form.** Above the list: a search field and a "Search" button, a
   state choice (All, Unread, Read, Archived), and a "Filters" part with
   tags, has highlights, has article text, source, a saved date range, and
   one attribute filter (a path and a value). "Clear" removes the search
   and each filter. The state maps to the query as follows:
   - All: `archived` and `read` are null;
   - Unread: `archived` false, `read` false;
   - Read: `archived` false, `read` true;
   - Archived: `archived` true, `read` null.
5. **The attribute filter.** The same rule as GH97-AC19: the path splits
   at each `.` into nested keys. A value that is valid JSON, but not an
   object or a list, is that JSON value. Any other value is a string. The
   function `attributesJson` moves from the desktop app to `atode_core`,
   so both apps use the same code. The desktop app does not change.
6. **The address.** The search and the filters are query parameters of
   the page address:

   | Parameter | Value |
   |---|---|
   | `q` | the search text |
   | `state` | `unread`, `read`, or `archived`; none is All |
   | `tag` | one tag; the parameter repeats for each tag |
   | `highlights` | `yes` or `no` |
   | `article` | `yes` or `no` |
   | `source` | a `LinkSource` name, for example `goodLinks` |
   | `from` | the first saved day, `YYYY-MM-DD` |
   | `to` | the last saved day, `YYYY-MM-DD` |
   | `attr` | the attribute path |
   | `value` | the attribute value |

   - The days are UTC days. `from` is `savedFrom` at 00:00 UTC of that
     day. `to` is `savedBefore` at 00:00 UTC of the next day, so the last
     day is in the range.
   - Each search replaces the address, with the parameters in the order of
     the table. The app does not add a history entry for each search.
   - At start, the app reads the parameters and runs that search. It
     ignores a parameter that is not valid, and the notice names it.
   - The `signin` and `github` parameters stay as in #43: the app removes
     them, and keeps the search parameters.
7. **Errors.** A refusal of the server (`InvalidListRequest`) shows its
   message as the notice, and the list keeps the last results. An
   attribute path with an empty key shows a notice, and no call runs. A
   401 signs the person out, as each account call does (M10-AC13).
8. **Measure** with 150,000 synthetic links on a local server, in Chrome:
   the time from "Search" to the first page, and of "Show more", for a
   text search and for each filter. The limit of one step is 3 seconds, as
   in GH77-AC58. The numbers go in the evidence of #99.

## Steps

1. Server: `account.findLinks` and the shared function. Integration tests.
2. `atode_core`: `attributesJson`. The desktop app uses it from there.
3. Web app: the search model and the address, the controller, the view.
   Unit tests.
4. E2E in headless Chrome on synthetic data, and the measurement with
   150,000 links.

## Acceptance criteria

```gherkin
Scenario: GH99-AC1 The web app finds links through its session
  Given a person signed in to the web app, with a session cookie and no API token
  And links of that account, and a link of another account, that hold the word "zephyr"
  When the web app calls account.findLinks with the text "zephyr"
  Then the page holds the links of that account only, with their customAttributes
```

Proof: server integration test.

```gherkin
Scenario: GH99-AC2 account.findLinks gives what link.find gives
  Given 7 links and a query with a text, a state, a tag, and an attributes filter
  When account.findLinks and link.find run with the same query, the limit 3, and each cursor that they give
  Then both give the same links in the same pages, and the last page has no cursor
  And a cursor of one call works in the other
```

Proof: server integration test.

```gherkin
Scenario: GH99-AC3 account.findLinks refuses what link.find refuses
  Given a limit of 0 or 101, a bad cursor, a text of 201 characters, an unknown source, attributes that are not a JSON object, or savedBefore not after savedFrom
  When account.findLinks runs with it
  Then the server answers InvalidListRequest
```

Proof: server integration test.

```gherkin
Scenario: GH99-AC4 account.findLinks needs the session
  Given a call with no session cookie, a wrong cookie, or a wrong Origin header
  When account.findLinks runs
  Then the server answers 401 and gives no link
```

Proof: server integration test.

```gherkin
Scenario: GH99-AC5 A search shows the links of the answer
  Given a signed-in web app
  When the person types "zephyr", picks Unread, and clicks Search
  Then the app calls account.findLinks with the text "zephyr", archived false, and read false
  And the list shows the links of the answer
```

Proof: controller test with a fake API.

```gherkin
Scenario: GH99-AC6 Each filter goes into the query
  Given the tags "travel" and "food", has highlights yes, has article text no, the source goodLinks, the days 2026-12-01 to 2026-12-03, and the attribute goodlinks.fields.wordCount with the value 1200
  When the person clicks Search
  Then the query has these tags, hasHighlights true, hasArticle false, the source goodLinks
  And savedFrom is 2026-12-01T00:00Z and savedBefore is 2026-12-04T00:00Z
  And the attributes are {"goodlinks":{"fields":{"wordCount":1200}}}
```

Proof: unit test of the search model.

```gherkin
Scenario: GH99-AC7 Show more reads the next page
  Given an answer with a cursor
  When the person clicks "Show more"
  Then the app calls account.findLinks with that cursor
  And the list adds the links of the next page
  And "Show more" is not there when the answer has no cursor
```

Proof: controller test.

```gherkin
Scenario: GH99-AC8 No search and no filter is the list of before
  Given a person who clears the search and each filter
  When the list shows
  Then it holds the newest links from account.recentLinks, as before
  And the address has no search parameter
```

Proof: controller test.

```gherkin
Scenario: GH99-AC9 The address holds the search
  Given the search "night trains", the state Read, the tags "travel" and "rail", and the days 2026-12-01 to 2026-12-03
  When the person clicks Search
  Then the address is /?q=night+trains&state=read&tag=travel&tag=rail&from=2026-12-01&to=2026-12-03
  And the app replaced the address and did not add a history entry
```

Proof: unit test of the address and controller test.

```gherkin
Scenario: GH99-AC10 A shared address runs its search
  Given a person who opens /?q=zephyr&state=archived&attr=goodlinks.fields.author&value=Ada
  When the web app starts and the person is signed in
  Then the form shows these values
  And the app calls account.findLinks with this query
```

Proof: controller test.

```gherkin
Scenario: GH99-AC11 A parameter that is not valid is ignored with a notice
  Given an address with state=old, highlights=maybe, or from=2026-13-40
  When the web app starts
  Then the app ignores that parameter, runs the search with the others, and the notice names the parameter
```

Proof: unit test of the address.

```gherkin
Scenario: GH99-AC12 A refusal keeps the results
  Given a list of results
  When the server refuses the next search with InvalidListRequest
  Then the notice shows the message of the server
  And the list keeps the results of before
```

Proof: controller test.

```gherkin
Scenario: GH99-AC13 An attribute path with an empty key is not sent
  Given the attribute path "goodlinks..author"
  When the person clicks Search
  Then no call runs, and the notice says that the path has an empty key
```

Proof: controller test.

```gherkin
Scenario: GH99-AC14 One attribute rule for both apps
  Given the path "goodlinks.fields.wordCount" and the value "1200", and the value "Ada"
  When atode_core makes the attributes
  Then they are {"goodlinks":{"fields":{"wordCount":1200}}} and {"goodlinks":{"fields":{"author":"Ada"}}}
  And the desktop tests of GH97-AC19 pass without a change
```

Proof: `atode_core` unit test and the desktop tests.

```gherkin
Scenario: GH99-AC15 Search and filter in Chrome
  Given a local server with synthetic links, and the web app signed in to it in headless Chrome
  When the person searches, sets a tag and an attribute filter, clicks "Show more", and opens the address of the search in a new page
  Then the list shows the expected links at each step
  And the new page shows the same search and the same first page
```

Proof: `e2e/scenarios/gh99_web_search_test.dart`.

```gherkin
Scenario: GH99-AC16 The time with 150,000 links
  Given 150,000 synthetic links on a local server
  When the web app in headless Chrome runs a text search, each filter, and "Show more"
  Then each step shows its first page in less than 3 seconds
  And the evidence of #99 has the time of each step
```

Proof: `e2e/scenarios/gh99_web_search_test.dart`, with the times in the
evidence.

## Not in scope

- A search in the archive view of #69.
- Edits of a link from the results. The web app does not change links,
  except the delete of #69.
- A deployed E2E. It runs after the server deploy that has
  `account.findLinks`, before the web release.
