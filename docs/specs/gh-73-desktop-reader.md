# GH-73 spec: a richer reader in the macOS desktop app

Issue: [#73](https://github.com/NakamaDevs/atode/issues/73).
GoodLinks data: [GH-41](gh-41-goodlinks-full-data.md).
Status: steps 1, 2, 4a, and 4b released; step 3 in progress.

## Goal

The macOS desktop app becomes the reader for long reading at a desk. The
phone app stays the reader for on the go. The desktop reader shows the
article text, the GoodLinks highlights and notes, and the facts of a link.
The person sets the font, the size, the width, and light or dark. The
reader works from the keyboard, and it finds words in the text.

## Design

### What the reader shows

The reader reads only data that the local copy already holds, and the
article text from its own source. It never changes a link in step 1 and
step 2.

| Item | Source |
|---|---|
| Title, URL, saved, read, archived, tags | The link |
| Summary | `customAttributes.goodlinks.fields.summary` (a string) |
| Author | `customAttributes.goodlinks.fields.author` (a string) |
| Word count | `customAttributes.goodlinks.fields.wordCount` (a positive integer), else the words of the article text |
| Reading time | The word count / 230 words a minute, rounded up, at least 1 minute |
| Highlights | `customAttributes.goodlinks.highlights`: each `content` (a string), its `note` (a string, optional), and its `createdAt`, oldest first |
| Article text | An `ArticleSource` (see below) |

A value of the wrong type is not shown. It never stops the reader. A
link with no GoodLinks data shows only the link fields.

### Article text

GH-41 Decision 6 keeps the article text out of `customAttributes`. It
goes to its own server table in a later GH-41 step, which is not built.
So the reader asks an `ArticleSource` for the Markdown text of a link:

- Step 1 has no real source in the app. The reader says "The article
  text is not stored yet. Open the link to read it." The tests give a
  source with synthetic Markdown.
- Step 3 adds the real source. See [Step 3: the article text from the
  server](#step-3-the-article-text-from-the-server).

The reader shows Markdown as plain blocks: headings (`#` to `###`),
paragraphs, block quotes (`>`), and list items (`-`, `*`, `1.`). It shows
other marks as text. It runs no HTML and loads no image or remote file.
No new package is needed.

### Reading settings

Settings for the reader, stored in the profile under
`atode.desktop.reader.v1`:

| Setting | Values | Default |
|---|---|---|
| Font | Sans (Inter), Serif (Georgia), Mono (Menlo) | Serif |
| Size | 14 to 26 points, in steps of 2 | 18 |
| Width | Narrow (560), Medium (680), Wide (820) logical pixels | Medium |
| Theme | Like the app, Light, Dark | Like the app |

A stored value that is not valid gives the default for that setting.

### Keyboard

In the list:

| Key | Action |
|---|---|
| Down, `j` | Select the next link |
| Up, `k` | Select the previous link |
| Return | Open the reader for the selected link |

In the reader:

| Key | Action |
|---|---|
| Escape | Close the reader. The link stays selected, and its row has the focus ([GH-151](gh-151-desktop-reader-focus.md)) |
| Command-F | Go to the search field of the text |
| Return, Command-G | Go to the next match |
| Shift-Return, Command-Shift-G | Go to the previous match |
| Command-= and Command-- | Make the text larger or smaller |

A key in a text field types in that field. A list key acts only when the
search field of the list does not have the focus.

### Search in the text

The search field of the reader finds the words in the title, the
summary, the highlights, the notes, and the article text, with any case.
It marks each match, shows "N of M", and scrolls to the current match.
An empty field marks nothing. No match shows "No match".

### Writes: notes, highlights, and tags (step 4)

The reader lets the person write three things: a note on the link,
highlights with notes, and tags.

1. **The `atode` namespace.** The note of the link and the highlights
   that the person makes go into `customAttributes.atode`. Atode never
   writes the `goodlinks` namespace. The GoodLinks highlights stay
   read-only, and the reader marks them "From GoodLinks".

   ```json
   {
     "atode": {
       "note": "Read again before the review.",
       "highlights": [
         {
           "id": "h3f9c2a1b7d4e6085",
           "content": "A change goes to the local copy first.",
           "note": "The rule of the desktop app.",
           "createdAt": "2026-12-15T09:30:00.000Z"
         }
       ]
     }
   }
   ```

   - `note` is optional: a string of 1 to 4,000 characters after trim.
     An empty note removes the key.
   - `highlights` is optional: a list, oldest first. `id` is `h` and 16
     random hexadecimal digits. `content` is 1 to 2,000 characters after
     trim. `note` is optional, with the rules of the link note.
     `createdAt` is a UTC ISO 8601 time.
   - The server adds `source` (`atode`) and `importedAt` to the
     namespace (GH-41 Decision 8). The reader ignores both keys.
   - The whole `customAttributes` must pass the GH-41 rules, which
     include the 64 KiB limit (GH41-AC2). The app checks the result
     before it stores a write. A write that fails changes nothing, and
     the app says why.

2. **One namespace for each write.** The client sync sends a whole link
   state with one clock for all of `customAttributes` (GH-41 Decision
   7). If the app sent its note that way, an old local copy of the
   `goodlinks` namespace could replace a newer import on the server. So
   the app sends the `atode` namespace only, with `link.putAttributes`.
   The server replaces only that namespace and never changes the others.

3. **Local first.** A write changes the local link at once. The sync
   state keeps the last `atode` value of each link in a queue, as it
   keeps the field changes. Each sync run:
   1. sends the queued values with `putAttributes`, at most 100 in one
      call, before it pushes the link states;
   2. removes each sent value from the queue, unless the person changed
      the link again during the call;
   3. drops a value that gets `notFound`: the link is deleted on the
      server, and the pull removes it.

   A pulled state of a link with a queued value keeps the local `atode`
   value. Other namespaces come from the server.

4. **A server with no `putAttributes`.** Server versions before 0.13.0
   do not have the call. The app then keeps the queue, runs the rest of
   the sync, and the status line says that notes wait for a newer
   server. The read, archive, and tag changes still sync.

5. **Tags are the lists.** Tags already have a column and their own clock
   (GH-41 Decision 4), and every app shows them. So the reader changes
   `Link.tags` with the tag rules of `atode_core` (trimmed, unique, not
   empty). A "list" is a tag. Atode has no second concept for lists.

6. **Make a highlight.** The article text in the reader is selectable.
   The person selects text and presses Command-Shift-H, or "Highlight" in
   the bar. The app adds a highlight with the selected text and no note.
   Each `atode` highlight has "Note…" and "Delete". A highlight can come
   only from the article text, so this part is useful only after step 3.
   Until then the tests give the article text through `ArticleSource`.

### Step 3: the article text from the server

The server keeps the article text of a link in its own table (GH-41
Decisions 9 to 11). The call `article.read(normalizedUrl)` gives
`ArticleData` or null. Null means that the link has no article, that the
account has no live link with that key, or that the link is a tombstone.

1. **On demand.** The reader opens at once with the facts, the note, and
   the highlights. In the place of the text it shows "Loading the article
   text…". Then it asks the server for the text of that one link. The
   desktop app downloads no article in the background, and a sync does
   not carry articles (GH-41 Decision 10).
2. **The call.** `AtodeApi.readArticle(normalizedUrl)` gives the Markdown
   or null. `AtodeService.readArticle(normalizedUrl)` opens the API of
   the profile and gives one `ArticleRead`:

   | Result | When | The reader shows |
   |---|---|---|
   | `text` | The server has the text | The article blocks |
   | `none` | The server gives null | "Atode has no text of this article. Open the link to read it." |
   | `notSignedIn` | The profile has no server or token | "Sign in to read the article text in Atode." |
   | `serverTooOld` | HTTP 404 from the server: a server before the `article` endpoint | "The server has no article text yet. Open the link to read it." |
   | `failed` | Another error: no network, a refused token, or a server error | "The article text did not load." and a **Try again** button |

   Server 0.14.0 answers a call of an unknown endpoint with HTTP 404
   (`ServerpodClientNotFound`). This was measured on a local server at
   the tag `server-v0.14.0`. An unknown method gives HTTP 400.
3. **A late answer.** When the person opens another link or closes the
   reader before the answer comes, the app drops the answer.
4. **A small cache in memory.** The app keeps the last 20 texts in
   memory, for one run of the app. A second open of a link shows its text
   with no call. The app keeps no `none` result, so a text that an import
   adds later shows at the next open. The app writes no article to disk.
   The backup mirror of the articles is GH-41 step 3c.
5. **The text is data.** The reader shows Markdown as plain blocks, as in
   step 1. It runs no HTML and loads no image or remote file. A text is
   at most 1 MiB (GH-41 Decision 12).

### Steps

| Step | Content | Release |
|---|---|---|
| 1 | The reader view: the facts, the highlights and notes, the article text through `ArticleSource`, and the reading settings | desktop minor |
| 2 | Keyboard navigation and search in the text | desktop minor |
| 3 | The article text from the server, on demand (GH73-AC25 to AC30) | desktop minor, after the server |
| 4a | The note of the link and the tags in the reader, and the `atode` namespace write in the sync | desktop minor |
| 4b | Make highlights from the selected article text, with a note, and delete them | desktop minor |

Each step has widget tests and screenshots from widget tests as its
evidence. The data is synthetic, on `example.com` and `atode.example`.
No test opens a window.

## Acceptance criteria

### Step 1: the reader view

```gherkin
Scenario: GH73-AC1 The reader reads the GoodLinks facts of a link
  Given a link with a GoodLinks summary, author, and word count of 1150
  When the reader content is read from the link
  Then it has the summary and the author
  And the word count is 1150 and the reading time is 5 minutes
```

```gherkin
Scenario: GH73-AC2 A value of the wrong type is not shown
  Given a link whose GoodLinks fields have a number as the summary and a string as the word count
  When the reader content is read from the link
  Then it has no summary and no word count
  And a link with no GoodLinks data gives only the link fields
```

```gherkin
Scenario: GH73-AC3 The highlights come oldest first with their notes
  Given a link with three GoodLinks highlights out of order, one with a note and one with no content
  When the reader content is read from the link
  Then it has the two highlights with content, oldest first
  And the note stays with its highlight

Scenario: GH73-AC3 One time form, and highlights with no time last
  Given highlights whose createdAt is a number of Unix seconds, ISO 8601 text, missing, or not a time
  When the reader content is read from the link
  Then the highlights with a time come oldest first, by one time form
  And the highlights with no time come after them, in their stored order
```

```gherkin
Scenario: GH73-AC4 The article text shows as plain blocks
  Given an article source that gives Markdown with a heading, a paragraph, a quote, and a list
  When the reader shows the link
  Then it shows each block as text, with no Markdown marks at the start
  And when the article has no word count field, the reading time comes from its words
```

```gherkin
Scenario: GH73-AC5 With no article text, the reader says so
  Given an article source that has no text for the link
  When the reader shows the link
  Then it says that the article text is not stored yet
  And it still shows the facts and the highlights
```

```gherkin
Scenario: GH73-AC6 The reader opens from the details pane
  Given a selected link in the list
  When the person selects Read
  Then the reader takes the place of the list and the details pane
  And Back closes it, and the same link stays selected
```

```gherkin
Scenario: GH73-AC7 The reading settings change the text and stay
  Given the reader is open
  When the person sets the font to Sans, the size to 22, the width to Wide, and the theme to Dark
  Then the text uses that font, size, and width on a dark page
  And the settings are the same after a new start of the app
```

```gherkin
Scenario: GH73-AC8 A stored setting that is not valid gives its default
  Given the profile has a reader size of 99 and a font that the app does not know
  When the app reads the settings
  Then the size is 18 and the font is Serif
```

```gherkin
Scenario: GH73-AC9 Screenshots of the reader are evidence
  Given synthetic links with GoodLinks data and article text
  When the screenshot test runs with ATODE_SHOTS set
  Then it writes the reader in the light and the dark theme as PNG files
  And it opens no window
```

### Step 2: keyboard and search

```gherkin
Scenario: GH73-AC10 The list moves with the keyboard
  Given three links in the list and the first one selected
  When the person presses Down, then j, then k
  Then the selection moves to the second, the third, and the second link
  And Return opens the reader for the selected link
```

```gherkin
Scenario: GH73-AC11 A key in the search field of the list types
  Given the search field of the list has the focus
  When the person presses j
  Then the list does not act on the key and the selection does not move
```

```gherkin
Scenario: GH73-AC12 Escape closes the reader and the size keys change the text
  Given the reader is open at size 18
  When the person presses Command-= two times
  Then the size is 22
  And Escape closes the reader
```

```gherkin
Scenario: GH73-AC13 Search finds the words in the text
  Given the reader shows a link whose summary, highlight, note, and article text have "synthetic"
  When the person presses Command-F and types "SYNTHETIC"
  Then the reader shows "1 of 4" and marks each match
  And Return shows "2 of 4" and Shift-Return shows "1 of 4" again
```

```gherkin
Scenario: GH73-AC14 A search with no match says so
  Given the reader is open
  When the person searches for a word that the text does not have
  Then the reader shows "No match" and marks nothing
```

### Step 4a: the note, the tags, and the namespace write

```gherkin
Scenario: GH73-AC15 A note goes into the atode namespace only
  Given a link with a goodlinks namespace
  When the person writes a note on the link in the reader
  Then customAttributes.atode.note has the trimmed note
  And the goodlinks namespace does not change
  And an empty note removes the note key
```

```gherkin
Scenario: GH73-AC16 A write that breaks a limit changes nothing
  Given a link whose customAttributes are near the 64 KiB limit
  When the person saves a note that makes them pass the limit
  Then the local link does not change and nothing is queued
  And the reader says that the note is too long for the link
```

```gherkin
Scenario: GH73-AC17 A namespace write is local first and queued
  Given a signed-in profile
  When the person saves a note
  Then the local link has the note at once
  And the sync state holds the atode value of the link in its queue
  And the queue keeps only the last value of each link
```

```gherkin
Scenario: GH73-AC18 The sync sends the queue with putAttributes
  Given queued atode values of 150 links
  When a sync run starts
  Then it calls putAttributes for the atode namespace in two calls of 100 and 50
  And it sends them before it pushes the link states
  And it removes the sent values from the queue
  And a value that gets notFound leaves the queue
```

```gherkin
Scenario: GH73-AC19 A pull keeps the queued local value
  Given a queued atode value that is not sent yet
  When a pulled state of the link has another atode value and a new goodlinks value
  Then the local link keeps its atode value
  And it takes the goodlinks value of the server
```

```gherkin
Scenario: GH73-AC20 A server with no putAttributes keeps the queue
  Given a server that does not know putAttributes
  When a sync run starts with a queued atode value and a read change
  Then the read change syncs
  And the atode value stays in the queue
  And the status line says that notes wait for a newer server
```

```gherkin
Scenario: GH73-AC21 The reader changes the tags of the link
  Given the reader of a link with the tags "work" and "later"
  When the person adds the tag "rust" and removes the tag "later"
  Then the link has the tags "work" and "rust"
  And the change syncs with the tags clock
```

### Step 4b: highlights

```gherkin
Scenario: GH73-AC22 The person makes a highlight from the article text
  Given the reader of a link with article text
  When the person selects text in the article and presses Command-Shift-H
  Then customAttributes.atode.highlights ends with the selected text, a new id, and the time
  And the reader shows it in the highlights with no "From GoodLinks" mark
```

```gherkin
Scenario: GH73-AC23 The person writes a note on a highlight and deletes another
  Given two atode highlights and one GoodLinks highlight in the reader
  When the person writes a note on the first with "Note…" and presses "Delete" on the second
  Then the first highlight has the note
  And the second highlight is gone from the atode namespace
  And the GoodLinks highlight has no "Note…" and no "Delete"
```

```gherkin
Scenario: GH73-AC24 Screenshots of the writes are evidence
  Given the screenshot test with ATODE_SHOTS
  When it draws the reader with a note, tags, and atode highlights
  Then it writes the light and the dark screenshot
```

### Step 3: the article text from the server

```gherkin
Scenario: GH73-AC25 The reader asks the server for the text on demand
  Given a signed-in profile and a link that has an article on the server
  When the person opens the reader of the link
  Then the reader shows the facts and "Loading the article text…" at once
  And the app makes one article.read call for the normalized URL of the link
  And the reader then shows the blocks of the text, and its word count
```

```gherkin
Scenario: GH73-AC26 A link with no article
  Given a link that the server has no article for
  When the person opens the reader of the link
  Then the reader shows "Atode has no text of this article. Open the link to read it."
  And it shows the facts, the note, and the highlights
```

```gherkin
Scenario: GH73-AC27 No sign-in and an old server
  Given a profile with no sign-in, and a server that answers article.read with HTTP 404
  When the person opens the reader with each of them
  Then with no sign-in the reader shows "Sign in to read the article text in Atode." and makes no call
  And with the old server it shows "The server has no article text yet. Open the link to read it."
```

```gherkin
Scenario: GH73-AC28 A failed call can try again
  Given a server that fails the first article.read call
  When the person opens the reader and then selects Try again
  Then the first view shows "The article text did not load." and a Try again button
  And after Try again the reader shows the text
```

```gherkin
Scenario: GH73-AC29 A late answer is dropped
  Given a slow article.read call for link A
  When the person opens the reader of link A, then the reader of link B, and the answer for A comes
  Then the reader shows the content of link B only
```

```gherkin
Scenario: GH73-AC30 A second open uses the memory cache
  Given the reader showed the text of a link once
  When the person opens the reader of that link again
  Then the reader shows the text with no new article.read call
  And a link that had no article makes a new call at each open
```

## Validation plan

- Unit tests of the reader content in `apps/desktop` (GH73-AC1 to AC3,
  AC8, and the Markdown blocks of AC4).
- Widget tests of the reader view, the settings, the keyboard, and the
  search (GH73-AC4 to AC7, AC10 to AC14). No window opens.
- The screenshot test with `ATODE_SHOTS` for the evidence of each
  release (GH73-AC9).
- Unit tests of the `atode` namespace rules and of the queue in
  `packages/atode_cli`, with a fake `putAttributes` (GH73-AC15 to AC20).
- Unit tests of `AtodeService.readArticle` in `packages/atode_cli` with
  a fake API (GH73-AC25 to AC27), and widget tests of the reader with a
  fake server (GH73-AC25 to AC30).
- `mise run desktop:check` and `mise run verify`.

## Risks

- Production has no article text until a CLI release with the GH-41
  import and a real import run. Until then each link shows "Atode has no
  text of this article", and step 3 is tested with synthetic data on a
  local fake server only.
- Each open of a link with no cached text makes one server call. The
  call reads one row by its key, and the reader opens at a human pace.
- The real GoodLinks import (GH-41) is not in production yet. The
  reader is tested with synthetic data in the GH-41 shape. A field that
  real data gives in another shape is not shown, and it does not stop
  the reader (GH73-AC2).
- Georgia and Menlo are fonts of macOS. On a Mac without them, Flutter
  uses a fallback font.
- Two devices that change the `atode` namespace of one link before they
  sync: the later `putAttributes` call wins the whole namespace, so a
  highlight or a note of the other device is lost. GH-82
  ([spec](gh-82-atode-attributes-merge.md)) merges the namespace by
  highlight.
- The production server must be 0.13.0 or later for the notes to sync.
  Until then the notes stay local and queued (GH73-AC20).
- A change to `packages/atode_cli` is a change of the CLI and the MCP
  components too. Their CHANGELOGs get a line, and their own release
  carries it.
