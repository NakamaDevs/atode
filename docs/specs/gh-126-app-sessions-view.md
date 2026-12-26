# GH-126 spec: a Sessions view in the desktop and mobile apps

Issue: [#126](https://github.com/NakamaDevs/atode/issues/126).
Builds on [gh-109-tab-sessions.md](gh-109-tab-sessions.md) (the session
rules) and [gh-108-large-lists.md](gh-108-large-lists.md) (the paged list).
Releases: the next desktop version, then the next mobile version. No server
release.

## Goal

"Save all tabs" in the extension saves each tab as a link with one session
tag. The desktop and mobile apps show these links with no group and no
label. With this change, both apps list the sessions, open one session, and
change it. A row in the main list names its session.

## What exists today

Read on `main` at `2a8a93a1`.

- **A session is a tag, `session:<name>`** (GH-109 decision 1). The server has
  no session record.
- **`account.listSessions`, `account.renameSession`, and
  `account.removeSession` need the session cookie of the web app.** They
  refuse the token of an app (`account_endpoint.dart`, `_webSession`). The
  apps cannot call them.
- **Each app has a full local copy of the links**, archived links too, and a
  queue of local changes. Each changed field has a clock. `link.update`
  merges the tags by their clock.
- **The desktop filter by tag** asks the server with `link.find`. Mobile has
  no filter.

## Decisions

1. **The apps make the list from the local copy.** The rule is the rule of
   `account.listSessions`: a session is the links that are not deleted and
   have the tag. Archived links count. The date is the newest `savedAt`. The
   newest session is first, and the tag decides between equal dates. The view
   works with no network. It shows what the last sync brought.
2. **A change is a change of the tags or of the archive state in the local
   copy.** The existing sync sends it with `link.update`. So the web app, the
   extension, and the other apps get it. This needs no server change.
3. **One change of a session is one write of the queue and one write of the
   store.** A session can have hundreds of links.
4. **The name rules are the rules of the server.** The app trims the name. A
   name has 1 to 100 characters. The new tag takes the place of the old tag,
   and the other tags stay.
5. **A rename never joins two sessions** (GH-109 decision 20). The app
   refuses a name that another session in the local copy has.
6. **The shared rules are in `atode_core`** (`session_tags.dart`): the prefix,
   the name rules, the groups, and the tag change. The search of a tag in the
   local copy is in `atode_local`. The web app, the extension, and the server
   keep their own code: a move there gives nothing to the user and needs
   three more releases.
7. **The search reads the lines of the link files, and decodes only the
   links of a session** (the method of GH-95). The index of GH-108 has no
   tags, and its format does not change. The app does this search only while
   a session view is open. With 150,000 synthetic links and 500 session links,
   it takes about 110 ms on an Apple M1 Max (compiled program, 2026-12-22).
8. **A session opens as a paged list**, with the list of GH-108. Archived
   links show too, with an "Archived" label.
9. **"Archive all" and "Remove session" ask first.** The apps cannot take a
   link out of the archive. "Remove session" says that the links stay.
10. **"Open all" on the desktop** opens each link in the browser, in the
    order of the list, which is the order of the tabs. The app starts one
    open command at a time, so the order stays. For more than 20 links it
    asks first.
11. **The label in the main list** is the name of the last session tag of
    the link: the extension adds a new tag at the end. A long name ends with
    "…". The label does not change the height of a row, because the list
    needs rows with one height.
12. **The main list does not change its content.** Session links stay in it
    (AC4).
13. **The tag filter of mobile reads the local copy**, so it works with no
    network. It takes one or more exact tags, with a comma between them, and
    a link must have each one, as on desktop.
14. **"Open all" on mobile opens one link for each tap** (owner decision,
    2026-12-26). `LinkHost` opens one URL in the default browser, and the
    app then goes to the background. iOS can refuse an open from there. So
    the first tap opens the first link, and the button then says "Open next
    (2 of 30)". The app takes the links at the first tap, so a sync does not
    change the order or the count. After the last link, the button says
    "Open all" again. A link that the system does not open stays the next
    one, so the person can try again. The app skips a URL that it never
    opens, and says so.
15. **The list of the sessions is a widget with no page** in both apps
    (`SessionsView`). The global navigation of
    [#133](https://github.com/NakamaDevs/atode/issues/133) can show it as its
    "Sessions" destination (#135, #136). Until then, a button in the bar at
    the top opens it as a page.
16. **A filtered list on mobile starts at its top and stores no place.** The
    full list comes back at the place that it had.

## Limits

- Two devices can give two sessions the same name while they have no
  network. The sync then joins the sessions. The server cannot refuse this,
  because `link.update` sees only tags.
- A link that another device adds to the session at the time of a rename or a
  removal keeps the old tag. The old session then shows with that link.
- The tags of a link have one clock. When two devices change the tags of one
  link, the later change wins, as before.
- "Open next" starts again at the first link when the person leaves the
  session, or when the system stops the app in the background.
- The first sync brings the links in pages. The list of sessions is complete
  after the sync.

## Acceptance criteria

```gherkin
Scenario: GH126-AC1 List the sessions
  Given a local copy with links of sessions and other links
  When I open "Sessions" in the app
  Then I see each session with its name, date, and number of links, newest first
  And archived links count, and deleted links do not
```

```gherkin
Scenario: GH126-AC2 Open and change a session
  Given a session with links
  When I open the session
  Then I see its links in the paged list
  And I can open all links, archive all links, rename the session, and remove the session tag
  And each change goes in the queue of the sync, and the other tags stay
  And a name that is not valid, or that another session has, changes nothing and shows the reason
```

```gherkin
Scenario: GH126-AC3 See the session of a link
  Given a link with a session tag in the main list
  When I click its session label
  Then the app opens that session
  And a link with no session tag has no label
```

```gherkin
Scenario: GH126-AC4 Keep session links in the main list
  Given unread links with and without a session tag
  When I open the app
  Then the main list shows all of them
```

```gherkin
Scenario: GH126-AC5 Filter by a tag on mobile
  Given links with different tags in the mobile app
  When I filter the list by a tag
  Then the list shows only the links with that tag
  And when I clear the filter, the list shows all links again
```

```gherkin
Scenario: GH126-AC6 Send a rename to the server
  Given a session that the server and an app have
  When I rename the session in the app and the app syncs
  Then each link on the server has the new tag in the place of the old tag
  And another client gets the new name with its next sync
```

Proof: `packages/atode_core/test/session_tags_test.dart`,
`packages/atode_local_io/test/session_scan_test.dart`,
`packages/atode_cli/test/sessions_test.dart`, and
`apps/desktop/test/sessions_test.dart` for the desktop part of AC1 to AC4.
`e2e/scenarios/gh126_app_sessions_test.dart` is the integration test of AC6
with a real local server. `apps/mobile/test/sessions_test.dart` is the mobile
part of AC1 to AC5, and `packages/atode_local/test/link_syncer_test.dart` has
the batch change that mobile uses. No automatic test covers the browser of a
real phone: check "Open next" on an iPhone and on an Android phone.
