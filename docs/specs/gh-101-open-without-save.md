# GH-101 spec: open the Chrome panel without a save

Issue: [#101](https://github.com/NakamaDevs/atode/issues/101), from Kei
(`kei-kusanagi`). Release: `chrome-extension-v0.15.0`.

## Goal

A click on the Atode button opens the panel and saves nothing. The panel has
the button "Save this page", which saves the active tab.

## What exists today

The popup sends `save` for the active tab each time it opens (M3-AC4). So a
person who only wants to read the list also saves the page.

## Decisions

1. **The popup saves only after a click on "Save this page".** This changes
   M3-AC4. The messages, the outcomes, the notices, and the badge do not
   change.
2. **The place.** "Save this page" is above "Save all tabs". It shows only
   when the popup has a tab. A popup that runs as a page in a tab has none.
3. **One save at a time.** The button is disabled until the worker answers.
   The list then loads again and keeps the search that it shows.
4. **The newest request wins.** A person can now click while the list loads.
   An answer of an older list request does not replace a newer list.
5. **The tooltip of the button is "Atode".** "Save to Atode" is no longer
   true. The right-click items "Save to Atode" and "Save this tab", and the
   shortcut `Ctrl+Shift+P`, still save with one action.
6. **No new option.** The option "A click on the Atode button saves all tabs
   of the window" (#109) does not change.

## Acceptance criteria

```gherkin
Scenario: GH101-AC1 Open the panel without a save
  Given a page that is not in Atode
  When the person opens the popup on that page
  Then the popup shows the list and the button "Save this page"
  And the worker gets no save message, and the page is not saved
```

Proof: controller test, view test, and E2E.

```gherkin
Scenario: GH101-AC2 Save the page with the button
  Given the open popup
  When the person clicks "Save this page"
  Then the worker saves the active tab one time
  And the popup shows the notice of the outcome and loads the list again
  And the list keeps the search that it showed
```

Proof: controller test and E2E.

```gherkin
Scenario: GH101-AC3 One save at a time
  Given a save that waits for the worker
  When the person clicks "Save this page" again
  Then the worker gets no second save message
  And the button works again after the answer, also after a failure
```

Proof: controller test and view test.

```gherkin
Scenario: GH101-AC4 A popup with no tab has no button
  Given a popup that runs as a page in a tab
  When it opens
  Then it does not show "Save this page"
```

Proof: controller test, view test, and E2E.

```gherkin
Scenario: GH101-AC5 An old answer does not replace a new list
  Given a list request that has no answer yet
  When a newer list request gets its answer first
  Then the popup keeps the newer list after the old answer comes
```

Proof: controller test.

## Limits

- The E2E opens the real toolbar popup with `chrome.action.openPopup()` from
  the worker. It does not press the toolbar button (M3, #109).
