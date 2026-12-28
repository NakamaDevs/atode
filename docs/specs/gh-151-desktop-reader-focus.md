# GH-151 spec: the desktop reader takes the focus

Issue: [#151](https://github.com/NakamaDevs/atode/issues/151).
Builds on [gh-73-desktop-reader.md](gh-73-desktop-reader.md) (the reader and
its keys).

## Problem

A person searches, selects a link, and opens the reader. The reader takes the
place of the list, so the control that had the focus goes away. Flutter then
gives the focus back to the control before it: the search field of the list.
The `autofocus` of the reader does nothing while another control has the
focus. So Escape and the other reader keys do not reach the reader.

## Decisions

1. **The reader asks for the focus when it opens.** It does so one time. A
   change of the article text or of a note does not move the focus.
2. **Escape and "Back" return the focus to the row of the selected link.** The
   row shows its focus ring, and the list keys and Return work from it.
3. **A list key moves the focus from the row to the list.** The ring does not
   stay on the old row when the selection moves.
4. **The list stays in the widget tree below the reader.** Before, the reader
   removed the list, and the list came back at an old place, such as the top.
   Then the selected row was often not on the screen, so it could not take the
   focus. The hidden list takes no focus, no key, and no pointer.
5. **The list takes the focus when the selected row is far from the screen.**
   A person can scroll away from the selected link before the reader opens.
   The list keeps its place, and its keys still start at the selected link.

## Acceptance

```gherkin
Scenario: GH151-AC1 The open reader has the focus
  Given the search field of the list had the focus before the selected link
  When the person opens the reader with "Read" or with Return
  Then the focus is in the reader and not in the search field
```

```gherkin
Scenario: GH151-AC2 Escape closes the reader and returns to the row
  Given the reader of the second link is open after a search
  When the person presses Escape
  Then the reader closes and the row of the second link has the focus
  And Return opens the reader of the same link again
  And after Escape, Down selects the next link and the old row has no focus
  And "Back" also returns the focus to the row of the selected link
  And a list that the person scrolled is at the same place as before
```

```gherkin
Scenario: GH151-AC3 A test covers the focus
  Given the widget tests of the desktop app
  When they run
  Then they check GH151-AC1 and GH151-AC2 on the full app
```

## Validation plan

- Widget tests in `apps/desktop/test/reader_focus_test.dart`. No window opens.
- `mise run desktop:check` and `mise run verify`.
