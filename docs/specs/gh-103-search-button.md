# GH-103 spec: a visible way to run the search in the Chrome panel

Issue: [#103](https://github.com/NakamaDevs/atode/issues/103), from Kei
(`kei-kusanagi`). Release: `chrome-extension-v0.15.0`.

## Goal

A person sees how to run the search in the panel. The list never shows the
results of a search that the person cleared.

## What exists today

Only Enter runs the search, and nothing on the panel says so. The X of the
field clears the text, but the list keeps the old results until Enter.

## Decisions

1. **A "Search" button** is next to the field. It submits the same form as
   Enter, so both run the same search.
2. **An empty field shows the newest links again.** The X and a delete of
   all the text do this at once, with no Enter. It runs only when the list
   shows a search.
3. **No search during typing.** Each key would send a request with a part
   of a word to the server. A search with no match reads each title, and
   the server limits the requests of a client (M9). A button solves the
   issue at no cost for the server.

## Acceptance criteria

```gherkin
Scenario: GH103-AC1 Run the search with the button
  Given the panel with a list of links
  When the person types a word and clicks "Search"
  Then the panel shows the links that match, as after Enter
```

Proof: view test and E2E.

```gherkin
Scenario: GH103-AC2 Clear the search
  Given the panel with the results of a search
  When the person clears the field
  Then the panel shows the newest links again, with no Enter
```

Proof: controller test and E2E.

```gherkin
Scenario: GH103-AC3 Typing sends nothing
  Given the panel with the newest links
  When the person types a word, or deletes a word that did not run
  Then the worker gets no message
```

Proof: controller test.
