# GH-109 spec: save all tabs of a window as a session

Issue: [#109](https://github.com/NakamaDevs/atode/issues/109).
Release: `chrome-extension-v0.14.0`. No server release.

## Goal

One action in the popup saves each tab of the window, pinned or not, to
Atode with one session tag. A second action also closes the tabs that it
saved. The popup lists the sessions and opens one again in a new window.

## What exists today

Read on `main` at `472edf5b`, and on the production commit `30e840985c11`.

- **`link.save(links)`** takes at most 100 links. It answers, for each
  link, the stored link and `created`. It changes nothing in a link that
  exists. The GoodLinks import uses this call.
- **`link.update(states)`** takes at most 100 states. It merges each field
  by its clock and answers the merged states.
- **`link.find(query, limit)`** takes exact tags and words. It gives
  archived links too, at most 100 in each page.
- **Request size.** The server refuses a request over 512 KiB.
- **The popup** saves the toolbar tab when it opens. The outbox sends
  `LinkState.created(link)` through `link.update`.

Production has the three calls. This feature needs no server change.

## Scope and non-goals

In scope: the two save actions, the list of sessions, and the reopen.

Not in scope:

- **All windows in one action.** One session is one window. A person saves
  each window from its own popup. A later issue can add it.
- The pinned state, tab groups, scroll positions, and form data. Atode has
  no field for them. A reopened tab is not pinned.
- A rename or a delete of a session.
- An automatic retry of a session. See decision 6.

## Decisions

1. **A session is a tag, `session:<name>`.** The default name is the local
   date and time, for example `session:2026-12-19-143205`. It has seconds,
   so two windows saved in one minute stay two sessions. A typed name also
   gets the prefix: without it, the popup cannot tell a session from
   another tag. A typed `session:` is not doubled. Spaces are trimmed and
   joined, and a name has at most 100 characters.
2. **Save first, then merge only the tag.** Each batch is one `link.save`
   with the tag in each link. A new link is then complete. For each link
   that exists, one `link.update` adds the tag. That state has the stored
   values with the clock `savedAt`, and only the tags have a new clock. So
   the stored title, read, archive, favorite, and `customAttributes` win.
   A plain `link.update` of a new state is not safe: its new clocks replace
   the tags and mark a read link as unread.
3. **The answer of the server decides.** A tab counts as saved only when
   the answer holds a live link with the session tag. When another device
   changed the tags at the same time, the extension adds the tag to the
   answered tags one more time. Then the tab counts as not saved.
4. **Batches.** A call has at most 100 links and 256 KiB. After 10 calls,
   the extension waits one second between calls (GH38-AC9). 300 tabs cost
   3 to 6 calls.
5. **Which tabs.** Each tab with an `http` or `https` address, also a tab
   that Chrome put to sleep. Other addresses (`chrome://`, `file://`,
   `about:`, extension pages) are skipped and counted. `Link.capture` is
   the only rule. A Chrome Web Store page has an `https` address, so Atode
   saves it: Atode saves each link that the person asks for (#70). Two tabs
   with one normalized URL give one link, and both count as saved.
6. **A failed session does not wait in the outbox.** The outbox sends full
   states, which is not safe for links that exist (decision 2). The tabs
   are still open, so nothing is lost. The popup says how many tabs were
   not saved and keeps the name in its field. A second click with the same
   name is safe: it saves the rest and makes no duplicate.
7. **Partial failure.** No answer, or a full account
   (`LinkQuotaExceeded`), stops the run. The batches before it stay saved.
   Another refusal fails only its batch. The popup shows the message of
   the server. The server takes or refuses a whole batch, so a full account
   can refuse up to 100 tabs although some of them have room.
8. **Close only what is saved.** "Save and close tabs" is a separate
   button, and the other button closes nothing. The worker reads the
   window again before it closes a tab. A tab that failed, was skipped, or
   shows another address since the save stays open. Pinned tabs close too,
   as the issue asks for the saved tabs. When no tab would stay, the worker
   first opens an empty tab, so the window stays.
9. **The worker does the work.** Chrome closes the popup on a click
   outside it. The worker reads the tabs, saves, and closes, so the run
   goes on. The badge of the active tab then shows `✓` or `!`.
10. **Sessions come from the server.** The popup reads them only after a
    click on "Sessions". The worker asks `link.find` for the word
    `session`, and collects the tags with the prefix. It reads at most 10
    pages (1,000 links). When more links follow, the popup says that older
    sessions can be missing and that counts can be low. The extension
    keeps no list.
11. **Reopen.** "Open" reads each page of the links with the exact tag,
    archived links too, and opens them in one new window. New links of a
    session keep the order of the tabs: the first tab gets the newest
    `savedAt`, and each next tab is one millisecond older. Links that
    existed before come after them. The button shows the number of tabs.
12. **Permission.** `tabs` gives the address and the title of each tab.
    `activeTab` gives only one tab. `tabs` covers each use of `activeTab`
    here, so it replaces it: the Store wants the narrowest set. Chrome
    shows "Read your browsing history" for `tabs`, and can turn off an
    installed Store copy until the person accepts. The extension is not in
    the Store yet. An optional permission avoids the warning at install,
    but the Store check refuses that key, and the issue asks for `tabs`.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

```gherkin
Scenario: GH109-AC1 Save each tab of the window
  Given a window has pinned and unpinned web tabs
  When I choose "Save all tabs"
  Then the server has one link for each address with one session tag
  And each tab stays open
```

```gherkin
Scenario: GH109-AC2 Name a session
  Given I type "Taxes 2026" as the name
  When I save the tabs
  Then the tag is "session:Taxes 2026"
  And with no name the tag is "session:" and the local date and time
```

```gherkin
Scenario: GH109-AC3 Keep the data of a link that exists
  Given a tab shows a saved link with tags, a favorite, a read time, an archive time and customAttributes
  When I save the tabs
  Then the link gains the session tag and no other field changes
  And there is no second link
```

```gherkin
Scenario: GH109-AC4 Skip pages that cannot be links
  Given the window has chrome, file, about and extension pages
  When I save the tabs
  Then they are skipped and the popup shows their number
```

```gherkin
Scenario: GH109-AC5 Save in batches
  Given a window has 250 web tabs
  When I save the tabs
  Then the extension makes 3 save calls of at most 100 links and 256 KiB
```

```gherkin
Scenario: GH109-AC6 Close only saved tabs
  Given one batch fails, and one saved tab moved to another address
  When I choose "Save and close tabs"
  Then only the saved tabs that did not move are closed
  And an empty tab opens first when no other tab would stay
```

```gherkin
Scenario: GH109-AC7 Report a failure
  Given the server does not answer, or the account is full
  When I save the tabs
  Then the popup shows the number of tabs not saved and the reason
  And nothing waits in the outbox, and each tab that was not saved stays open
  And a second save with the same name saves the rest with no duplicate
```

```gherkin
Scenario: GH109-AC8 Confirm the tag
  Given another device changes the tags between the two calls
  When the answer has no session tag
  Then the extension adds the tag to the answered tags one time
  And a link that still has no tag, or is deleted, counts as not saved
```

```gherkin
Scenario: GH109-AC9 List the sessions
  Given the server has links with session tags
  When I choose "Sessions"
  Then the popup shows each name with its number of links, newest first
  And a partial list says so
```

```gherkin
Scenario: GH109-AC10 Open a session again
  Given a session has more links than one page, and one is archived
  When I choose "Open"
  Then one new window has each link, in the order of the answer
```

```gherkin
Scenario: GH109-AC11 Ask for the least permission
  Given the built extension
  When Chrome reads its manifest
  Then it asks for tabs and not for activeTab
  And the Store reasons and the privacy answers name the tabs permission
```

```gherkin
Scenario: GH109-AC12 Sign in first
  Given no server is set
  When I save the tabs
  Then the popup says that I must sign in, and no tab closes
```

Proof: unit tests in `apps/chrome_extension/test/` for AC1 to AC12. AC1 to
AC4, AC6, AC7, AC9, and AC10 also run in a headless Chrome against a local
server in `e2e/scenarios/gh109_tab_sessions_test.dart`.

## Risks

- Another device can add a tag between `link.save` and `link.update`. The
  tags have one clock for the full list, so the later write wins and that
  other tag is lost. The time between the calls is usually less than a
  second.
- A session of hundreds of links opens hundreds of tabs at once.
- The privacy policy draft (#84) says that Atode does not read other tabs.
  That is false with this feature. The policy must change before the Store
  submission.
