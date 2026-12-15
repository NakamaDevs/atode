# GH-73 spec: a richer reader in the macOS desktop app

Issue: [#73](https://github.com/NakamaDevs/atode/issues/73).
GoodLinks data: [GH-41](gh-41-goodlinks-full-data.md).
Status: step 1 in progress.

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
- A later step of this issue adds the real source, after the GH-41
  article step is live: the server call, and a local cache.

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
| Escape | Close the reader. The link stays selected |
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

### Steps

| Step | Content | Release |
|---|---|---|
| 1 | The reader view: the facts, the highlights and notes, the article text through `ArticleSource`, and the reading settings | desktop minor |
| 2 | Keyboard navigation and search in the text | desktop minor |
| 3 | The real article source, after the GH-41 article step is live | desktop minor, after the server |
| 4 | Make highlights and notes, and lists or tags. It needs its own spec part, because it writes `customAttributes` | later |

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

## Validation plan

- Unit tests of the reader content in `apps/desktop` (GH73-AC1 to AC3,
  AC8, and the Markdown blocks of AC4).
- Widget tests of the reader view, the settings, the keyboard, and the
  search (GH73-AC4 to AC7, AC10 to AC14). No window opens.
- The screenshot test with `ATODE_SHOTS` for the evidence of each
  release (GH73-AC9).
- `mise run desktop:check` and `mise run verify`.

## Risks

- Until the GH-41 article step is live, the reader has no article text
  in the app. It shows the facts and the highlights only.
- The real GoodLinks import (GH-41) is not in production yet. The
  reader is tested with synthetic data in the GH-41 shape. A field that
  real data gives in another shape is not shown, and it does not stop
  the reader (GH73-AC2).
- Georgia and Menlo are fonts of macOS. On a Mac without them, Flutter
  uses a fallback font.
