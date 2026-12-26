# GH-133. Open saved links first

[Issue #133](https://github.com/NakamaDevs/atode/issues/133) · Web implementation · Shared design

A reader signs in to find a saved page or reopen a group of tabs.
Show **Saved links** first. Keep **Sessions** and **Settings** one choice away.
Keep account management out of the reading list.

Offer a left sidebar and a top strip of three fixed, Chrome-like tabs.
Both use the same three links in the same order. The strip has no close or new-tab buttons.
**Use top tabs by default.** Keep the sidebar as a local preference.
Use a hamburger button and a dismissible vertical drawer below **800 CSS pixels**.
The design review used synthetic records. The app keeps the current security checks and save operations.

## One design across surfaces

Use the [shadcn web theme](gh-65-shadcn-web-look.md) and its [Flutter counterpart](gh-60-shad-ui.md).
Keep zinc, the cyan accent, bundled Inter, Luma controls and the 5.8 px base radius.
Use the same names, icons, selection treatment, row hierarchy and order everywhere.
Adapt the arrangement to available space and keep each platform's native inputs.
Use local site markers. Never fetch favicons for a private reading list.

Edit navigation dimensions and colors in [the Elyx project](../../design/README.md).
Use the [pnpm setup](../../design/README.md#edit-once) to install the pinned CLI under `tools/design`.
Run `mise run design:sync` to export both appearances and update the shared CSS and Flutter constants.
Review the design and its generated changes together. Run `mise run design:check` to compare the export and validate the boards.
The ordinary script tests check the source fingerprint and both outputs offline.
Keep the shadcn base in its existing packages. Generate only the shared additions.
The web app, admin and extension already load the same CSS. Desktop and mobile share the Flutter package.
No app reads design files, generates UI from prompts or contacts a model at runtime.

Use local, deterministic components for every user-facing surface. Keep A2UI for design experiments.
Jaspr owns the web markup. Flutter uses shad widgets. Chrome uses compact web controls.
Keep all prototype controls, fixtures and renderer dependencies outside the shipped app.

## What the comparison showed

Chrome opened the unchanged Jaspr entry with the same 14 synthetic links and three groups.
The first link started below both initial viewports. Account controls occupied the available space.
The prototype puts each account section in Settings.

| CSS viewport | Original first row | Top tabs | Left sidebar | Drawer |
| --- | --- | --- | --- | --- |
| 1440 × 900 | y = 927, zero rows | 7 rows, 970 px | 8 rows, 970 px | — |
| 1280 × 800 | — | 6 rows, 970 px | 6 rows, 937 px | — |
| 1024 × 768 | — | 5 rows, 934 px | 6 rows, 729 px | — |
| 800 × 850 | — | 6 rows, 730 px | 7 rows, 525 px | — |
| 799 × 850 | — | — | — | 6 rows, 729 px |
| 390 × 844 | y = 1253, zero rows | — | — | 6 rows, 350 px |

Each prototype cell gives complete rows before scrolling and list width. The count excludes the review controls.
At 1440 × 900, the first row starts at y = 284 with tabs or 226 with the sidebar.
At 390 × 844, it starts at y = 246. Both themes gave the same counts.

Tabs leave 205 extra pixels for titles at 800 and 1024 pixels. The sidebar often shows one more row.
Three destinations fit on one line at 800 pixels. At 799 pixels, the drawer preserves the list width.
At 200% browser zoom, the viewport measured 720 CSS pixels. The drawer replaced the sidebar without losing filters.
These are layout observations. A reader study could change the default or the breakpoint.

## Baseline at `dcb07e169791629437cd141abf863fbdf40e3ec5`

| Surface | Source and consequence |
| --- | --- |
| Web entry | [main.dart](../../apps/web/web/main.dart) starts Jaspr 0.23.5 with a same-origin client. It listens for fragment and visibility changes. Its navigation callback uses `replaceState`. Simply adding links would lose history entries. |
| Home | [AppView](../../apps/web/lib/src/app_view.dart) renders passkeys, recovery email, devices and backups before Saved links. It puts account data last. The Sessions button lives inside Saved links. |
| State | [AppController](../../apps/web/lib/src/app_controller.dart) checks the account before loading private data. Its reload also reads settings. Moving markup alone would retain those requests. Keep the check. Load secondary data on demand in the production slice. |
| Links | [WebSearch](../../apps/web/lib/src/search.dart) parses search parameters. [BrowserViewport](../../apps/web/lib/src/browser_viewport.dart) stores the list position per tab. [LinkPager](../../apps/web/lib/src/link_pager.dart) bounds the rendered rows. |
| Sessions | [SessionsController](../../apps/web/lib/src/sessions_controller.dart) reads up to 500 groups and pages a selected tag. It refreshes the list on return unless an edit or confirmation needs protection. |
| Security | [AppView](../../apps/web/lib/src/app_view.dart) asks before passkey deletion, device revocation and token rotation. [AccountDataController](../../apps/web/lib/src/account_data_controller.dart) handles a separate export and deletion page. |
| Chrome | [SessionService](../../apps/chrome_extension/lib/src/session_service.dart) builds the Save All address. It checks completion, the URL before the fragment and the exact page title `Atode` before closing eligible tabs. |

## Web behavior

Use a single main landmark. Keep a skip link, a named navigation landmark and one current link.
Use ordinary anchors with real addresses and `aria-current="page"` in both wide layouts.
The top strip changes page, so it follows link keyboard behavior. Reserve Tab and Enter for normal browsing.
Keep the document title `Atode`. Use the visible heading and a polite status for orientation.
Hide the wide navigation when the drawer replaces it.
Put the layout preference in Settings. Keep comparison controls out of the product.

| Address or action | Result |
| --- | --- |
| `/` | Check sign-in. Show Saved links, newest first. Put search, filters and Archived links here. |
| `/?q=field&state=unread&tag=design` | Restore the applied search. Preserve repeated tags and all [GH-99](gh-99-web-search.md) fields. A session tag without the fragment remains a link filter. |
| `/#sessions` | List saved sessions. Keep All sessions, Rename and Remove session within Sessions. |
| `/?tag=session%3AField+notes#sessions` | Select the first session tag after decoding once. Show its individual links. Preserve the extension's address on load. |
| `/#settings` | Show sign-in methods, recovery email, devices, backup reports and the account data entry. Keep sign-out accessible. |
| New destination, open session, submit search or clear filters | Push one entry for each changed location. Keep edits local until submission. Do not push during typing, layout changes or restoration. |
| Back, Forward or a changed fragment | Resolve the whole address once. Handle both `popstate` and `hashchange`. Ignore duplicate notifications and stale requests. Restore the entry's filters, list position and initiating focus where possible. |
| Reload or direct entry | Reconstruct from the URL after the access check. A new tab has no previous search. Keep the last Links return address separate from session tags. |
| Renamed, removed or unavailable session | Replace a renamed detail with its encoded address. Replace a missing detail with the list and explain why. Never delete its links. |
| Invalid value, unavailable storage or missing target | Use existing search validation. Fall back to the default layout in memory. Focus the destination heading when the old control no longer exists. |

Compare the full URL, including the query. A second group can keep the same `#sessions` fragment.
[Chrome's tab adapter](../../apps/chrome_extension/lib/src/chrome_api.dart) calls `chrome.tabs.update` on the matching tab.
A changed query loads a new document. If only the fragment changes, the adapter also requests a reload.
Read the complete URL at startup and on traversal. Never depend on `hashchange` alone.

Keep `q`, `state`, every `tag`, `highlights`, `article`, `source`, `from`, `to`, `attr` and `value` separate from layout.
Persist only an allowlisted presentation preference across visits. Never store credentials, account data or confirmation state in navigation.
Use per-entry state for return position and focus. Scope any retained list state to the signed-in account.
Keep `BrowserViewport` and `AppController._restorePlace` responsible for the account-scoped `atode.list.v1` entry.
Keep its account check, page cache and row offset intact when navigating.
Ignore another reader's saved position, focus and return address. Keep layout independent of the account.
Clear private state on sign-out or a 401. Recheck access before showing a restored private page.
Check `account.me` at startup and before loading a new destination.
If the name changes, clear the old view before loading any destination.
The current account response has no stable ID. Two identical display names cannot prove the same identity.
Keep cached records in memory. Never use a name to authorize a server operation.

Keep one saved record per normalized URL. A [session](gh-109-tab-sessions.md) is a `session:<name>` tag.
One URL can appear in several groups and once in Saved links.
Save All still adds the tag to an existing link. Preserve its read state, archive, title, other tags and attributes.
Keep archived links available under the existing filters. Retain archive selection, confirmation and pagination.

### Size and focus

Start the drawer below **800 CSS pixels**. Test both sides of the boundary, phone landscape and zoom.
Generate the browser media query from the same width as the CSS and Flutter exports.
Read it at startup. WebKit can run the deferred Jaspr entry before CSS values become available.
At wider sizes, keep the navigation visible while the reader scrolls.
Restore the chosen wide layout after resizing. Do not save the drawer as a preference.
Keep one active navigation set in the accessibility tree.
Let Tab and Shift+Tab follow document order. Enter activates the focused destination.
Offer a skip link. Keep search, list actions and the layout preference reachable by keyboard.

Open the vertical drawer with a named button. Expose its expanded state and controlled element.
Focus the current link. Contain focus and prevent background interaction.
Close with Escape, the close button, the backdrop or a selection.
Dismissal returns focus to the trigger. Selection focuses the destination heading.
If a resize hides a focused control, move focus to its visible equivalent.
Keep a visible focus indicator and allow long names to wrap. Respect reduced motion.

| State | Reader experience |
| --- | --- |
| Loading or signed out | Wait for the existing access decision. Show no private navigation or data before it. Keep the existing sign-in choices. |
| Ready, empty or filtered | Show individual links, a first-save hint or a clear-filter action. Distinguish an empty library from zero matches. |
| Loading failed | Keep the destination and valid filters. Offer retry where the operation is safe. Never show stale private rows after a 401. |
| Renaming or confirming | Keep the draft through a layout switch. Cancel or dismiss without writing. Discard pending actions on navigation. Never restore them through history. |
| Completed | Announce the outcome. Keep the reader on the relevant list or detail. Restore focus to a control that still exists. |

### Sign-in and Settings

Keep [the server's existing page paths](../../packages/atode_server/lib/src/web/web_files.dart).
Handle `/invite`, `/recover`, `/verify-email`, `/recover-email` and `/delete-account` before global fragments.
Keep the one-use cleanup of `signin`, `github` and sensitive fragments. Never copy these into return addresses.
Retain same-origin checks, existing cookie handling, account restrictions and POST sign-out.
Keep the one-time recovery panel visible through loading failures. Keep device tokens transient and clear them on dismissal.
Preserve the server's refusal to delete the last passkey without linked GitHub.
Only eligible devices can rotate a token. Keep the original warning and explicit confirmation for each action.
Preserve the unavailable-email state. Opening Settings must never start recovery.
Keep export, recent sign-in and the typed account name on the separate deletion path.
Use synthetic data for the review. Run mutation tests only on isolated accounts.

### Web implementation order

1. Add the failing web tests to the application. Run the real entry against an isolated account fixture.
2. Keep the access check ahead of the shell. Move the existing view sections intact before changing their loading order.
3. Give one controller ownership of URL parsing, history, focus and the current destination.
   Keep link paging, group paging, archive selection and confirmation logic in their existing controllers.
4. Fetch Settings data only when needed. Cancel or ignore late results after route changes and account resets.
   Keep visibility refresh for Sessions. Protect in-progress edits while a refresh runs.
5. Repeat the browser matrix with the real controller. Test signed-out, expired-session, disabled-email and recovery paths separately.
   To roll back the shell, restore the existing view and ignore the local preference. Keep saved records unchanged.

### Renderer experiment

Compare the deterministic Jaspr client with the [official Flutter renderer](https://a2ui.org/concepts/sdks/#renderer-sdk).
Feed both the same local navigation and link fixtures. Permit only three destination events.
Keep navigation decisions, permissions and Settings actions in the host. Reject unknown components, functions and events.
Record which widgets use the protocol and which the host renders.
Label any fallback explicitly. A successful build alone cannot prove rendering.

The coding tool used ChatGPT sign-in during the experiment. This affects development only.
The web app depends on Jaspr, the client and the core package. It needs no model service.
Use no agent transport, paid API or application API key. Keep the experiment outside production packages.

**Keep Jaspr for web navigation.** The [official SDK list](https://a2ui.org/concepts/sdks/#renderer-sdk) identifies a Flutter renderer.
This review found no official Jaspr renderer there.
The deterministic Jaspr reference builds ordinary links and uses the existing `WebSearch` parser.
It reads validated labels. Invalid navigation input produces a visible local fallback notice.

The Flutter Web build used [a2ui_flutter 0.7.0](https://pub.dev/packages/a2ui_flutter/versions/0.7.0)
and [a2ui_core 0.11.0](https://pub.dev/packages/a2ui_core/versions/0.11.0) with Flutter 3.50.2.
Its real `A2uiSurface` displayed the JSON buttons horizontally and vertically.
The host selected the orientation, dispatched the three events and managed history, focus and the drawer.
Flutter rejected unreviewed input without substituting buttons. The host rendered the sample pages.
Only the Jaspr reference offers interactive Settings confirmations.

Both hosts loaded the same fixture in Chrome. A fresh visit transferred about 1.25 MB for Jaspr and 10.34 MB for Flutter.
These uncompressed response totals include fonts and, for Flutter, CanvasKit. They cannot isolate the cost of A2UI.
Native links already support addresses, normal keyboard behavior and a current-page indicator.
Adding a second renderer and a validation layer gives little benefit for three fixed destinations.

### Prototype iterations and the saved iteration

The owner decided this on 2026-12-26 ([comment on #133](https://github.com/NakamaDevs/atode/issues/133)).
Use A2UI to make and compare several prototype iterations quickly. Keep each iteration outside the app packages.
When the owner picks the best iteration, save it in `design/iterations/<surface>/`:

- `surface.json`: the A2UI messages of that iteration, with synthetic data only.
- `README.md`: the date, the owner's choice and the issue.
- Screenshots: wide and phone widths, in light and dark.

The apps do not read `surface.json` at runtime. Jaspr (web, extension) and Flutter (desktop, mobile)
build the saved iteration by hand, with ordinary routes, history, focus and the shared tokens.
No app ships an A2UI renderer, a model or a prompt.

A contract test in each app reads the saved `surface.json` offline. It checks that the app's
destinations, labels, order and states match the saved iteration. A new iteration changes the saved
file first. Then the failing contract tests show each app that must change.

For navigation, the saved iteration is the Jaspr preview of 2026-12-26
(`docs/research/gh-133/fixture.json` on the review branch). [#143](https://github.com/NakamaDevs/atode/issues/143) saves it. The Flutter A2UI page in that review is an
experiment and is not a reference.

## Web acceptance

```gherkin
Scenario: GH133-AC1 Open the library first
  Given the reader has a valid session and saved links
  When the reader opens the root address
  Then Saved links and a saved item appear in the first viewport
  And the main content has no account management panels
  And the navigation marks only Saved links as current
```

```gherkin
Scenario: GH133-AC2 Open a saved group from Chrome
  Given Save All generated an encoded session address
  When the reader opens or refreshes that address
  Then Sessions shows that group and its links
  And the page keeps the title Atode and the original query
  And a tag without the sessions fragment still filters Saved links

Scenario: GH133-AC2 Receive a second session in the same browser tab
  Given the open tab shows /?tag=session%3AField+notes#sessions
  When Chrome sends /?tag=session%3AMaps+%2B+caf%C3%A9s#sessions to that tab
  Then the same tab shows Maps + cafés and its four links
  And Back and Forward each restore the right group even without a hash change
  And reloading keeps the selected group and the title Atode
```

```gherkin
Scenario: GH133-AC3 Recover the exact search
  Given the reader applied a search with multiple filters
  When the reader opens Sessions and Settings and uses Back and Forward
  Then each history step shows its own destination and filters
  And returning to Saved links restores the applied search and focus
  And a refresh keeps the address meaningful

Scenario: GH133-AC3 Follow a result directly into its group
  Given the address is /?q=stations&state=unread
  When the reader opens Alpha & Beta from that result and then opens Settings
  Then one Back returns to /?tag=session%3AAlpha+%26+Beta#sessions
  And the next Back restores the unread search and the initiating row
  And Forward visits the group and then Settings
  And reloading each entry preserves its address and content
  And the account's saved list position stays intact

Scenario: GH133-AC3 Isolate return state between readers
  Given a reader opened Settings from a filtered list
  When another reader opens Settings in the same tab
  Then Saved links has no return filter or focus from the previous reader
  And the local wide layout remains available
```

```gherkin
Scenario: GH133-AC4 Change the wide layout
  Given a wide browser has an active search or session
  When the reader switches between sidebar and top tabs and reloads
  Then the last wide preference applies without a new history entry
  And the route and filters stay intact

Scenario: GH133-AC4 Ignore an unusable preference
  Given the saved preference is invalid or storage refuses access
  When the reader opens the library
  Then the default layout works and the reader can still switch layouts
```

```gherkin
Scenario: GH133-AC5 Reload on a phone before the stylesheet is ready
  Given a 390 CSS pixel viewport and a delayed navigation stylesheet
  When the reader reloads Settings
  Then the menu button appears without horizontal scrolling
  And the layout still changes at the shared width

Scenario: GH133-AC5 Resize with an open drawer
  Given a reader chose the sidebar on a wide screen
  When the viewport shrinks below 800 CSS pixels and the reader opens the menu
  Then the drawer shows the three destinations vertically
  And widening the viewport closes it and restores the sidebar and visible focus
```

```gherkin
Scenario: GH133-AC6 Navigate with a keyboard
  Given the narrow menu button has focus
  When the reader presses Enter and moves with Tab and Shift Tab
  Then focus stays inside the drawer
  And Escape returns focus to the button
  And choosing a destination closes the drawer and focuses its heading
  And the status announces the destination
```

```gherkin
Scenario: GH133-AC7 Keep one saved link in two views
  Given a saved URL belongs to two sessions
  When the reader opens each session and Saved links
  Then the same link appears once in each view
  And renaming or removing a group preserves the link and its other tags
  And session actions stay out of global navigation
```

```gherkin
Scenario: GH133-AC8 Protect account actions
  Given the reader opens Settings
  When the reader requests passkey deletion, device revocation or eligible token rotation
  Then the original warning and separate confirmation appear
  And canceling or leaving makes no change
  And history cannot replay a pending action
  And recovery stays inactive

Scenario: GH133-AC8 Return focus from a confirmation
  Given the reader uses the keyboard to request a sensitive action
  When the app asks for confirmation
  Then Cancel has focus and a warning explains the action
  And canceling returns focus to the original action
  And a new device token takes focus at the panel heading
```

```gherkin
Scenario: GH133-AC9 Keep protected routes separate
  Given the reader has signed out or used a special sign-in path
  When the browser presents a private destination or a sensitive fragment
  Then the existing access and one-use address rules take priority
  And private content and credentials stay out of navigation history

Scenario: GH133-AC9 Check access on a cached return
  Given the reader leaves a filtered list for Settings
  When Back would reuse its cached rows after the session expires
  Then the sign-in page replaces the private controls and clears the cached list
  And a passkey sign-in rechecks the latest address

Scenario: GH133-AC9 Check the reader before changing pages
  Given a reader opened a filtered list
  And another tab signed in a reader with a different name
  When the first tab opens Settings, Sessions, the archive or another search address
  Then the app clears the old view and asks the reader to sign in
  And it keeps the new reader's data out of the old view

Scenario: GH133-AC9 Remove callback parameters without another history entry
  Given a return address includes signin, github and a session tag
  When the app consumes the sign-in results
  Then replaceState removes both callback parameters and keeps the tag and fragment
  And Back returns to the page before the callback
  And Forward opens only the clean address
```

```gherkin
Scenario: GH133-AC10 Recover from an empty result or a missing group
  Given a search has no matches or a group no longer exists
  When the reader opens its address
  Then the reader can clear the search or return to all sessions
  And the page explains the result without losing saved links
```

```gherkin
Scenario: GH133-AC11 Compare the same three destinations
  Given a synthetic navigation surface and saved links
  When the reviewer selects each destination in Jaspr and Flutter Web
  Then each working renderer shows the corresponding fixture content
  And only the three known navigation events can change destinations
  And the evidence identifies the renderer and any fallback
```

```gherkin
Scenario: GH133-AC15 Share the approved design without a runtime generator
  Given web, extension and Flutter builds use their existing shadcn themes
  When the navigation token check runs
  Then CSS and Dart have the same dimensions and both color sets
  And a changed design token or output fails the check until the developer regenerates it
  And the application can render all destinations without a model service
```

## Later slices

Reuse [#126](https://github.com/NakamaDevs/atode/issues/126) for Flutter Sessions across desktop and mobile.
This review leaves the physical extension checks in [#109](https://github.com/NakamaDevs/atode/issues/109) open.
It also leaves the production browser check in [#99](https://github.com/NakamaDevs/atode/issues/99) open.

### 1. Flutter desktop

[LinksScreen](../../apps/desktop/lib/src/ui/atode_app.dart) owns search, filters, list and detail panes.
It pushes Settings with `ShadPageRoute`. Its title bar also offers Save a link and Sync now.
Use the same three destinations after web review. Add Sessions without replacing the existing local reader.
Keep Unread, Read and Archived inside Saved links. Keep sync and save actions accessible.
Measure the remaining width for both panes before adopting a sidebar. Test shrinking and expanding the real window.

```gherkin
Scenario: GH133-AC12 Keep desktop reader context
  Given a desktop reader selected a result in a filtered list
  When the reader opens Sessions and Settings and returns to Saved links
  Then the query, selection, list position and detail pane remain available
  And the arrow keys, J, K and Enter still operate on the focused list
  And opening a session leaves the local saved record intact
```

[Issue #135](https://github.com/NakamaDevs/atode/issues/135) builds this slice.

| Desktop part | Behavior |
| --- | --- |
| Destinations | Saved links, Sessions and Settings, in that order, with the icons of the web app. |
| Actions | Save a link and Sync now stay in the bar on each destination. |
| Saved links | The default. It keeps its state while another destination shows. It holds Unread, Read and Archived, the search, the list, the details and the reader. |
| Sessions | The list from [#126](gh-126-app-sessions-view.md). An open session shows inside this destination, with the navigation in view. |
| Back from a session | Returns to the place that opened it: the list of sessions, or Saved links after a click on a session label. |
| Settings | The sections as before, and the choice between Top tabs and Left sidebar. |
| Row | Site marker, title, host, session, state, date and the read and archive buttons. The details pane shows the full URL. |
| Count | The number next to the heading. It stays hidden while the server has more results. |

The app has no address and no history. The sync, the search and the local store do not change.

**Width.** The list and the details pane share the width that the navigation leaves, in the ratio 3:2.
The sidebar takes 18% of the window, from 205 to 252 pixels.
Use it only when at least 800 pixels stay for the two panes. Then no pane is narrower than with tabs at 800 pixels.
Below that width, the top tabs replace the sidebar. The app keeps the choice and restores the sidebar in a wider window.
Below 800 pixels, a menu button opens the drawer.

These are the measured sizes in the macOS window, from `apps/desktop/integration_test/navigation_window_test.dart`:

| Window width | Navigation with the sidebar choice | Width for the panes | List | Details |
| --- | --- | --- | --- | --- |
| 1440 | Sidebar, 252 | 1188 | 712 | 475 |
| 1005 | Sidebar, 205 | 800 | 479 | 320 |
| 1004 | Top tabs | 1004 | 602 | 401 |
| 800 | Top tabs | 800 | 479 | 320 |
| 799 | Drawer | 799 | 479 | 319 |
| 640 | Drawer | 640 | 383 | 256 |

A line of one pixel separates the panes.

In a list narrower than 560 pixels, a row hides the state text and the date. The dot or the icon of the state stays.

```gherkin
Scenario: GH135-AC1 Show the three destinations
  Given a signed-in desktop reader
  When the reader selects each destination
  Then the app shows its content and marks only that destination as selected
  And Save a link and Sync now stay available
```

```gherkin
Scenario: GH135-AC2 Match the saved iteration
  Given the saved navigation iteration
  When the contract test compares it with the tabs, the sidebar and the drawer
  Then the destinations, the labels, the order and the selected state match
  And the app does not read the iteration at runtime
```

```gherkin
Scenario: GH135-AC3 Keep room for both panes
  Given the reader chose the left sidebar and selected a link
  When the window shrinks and grows
  Then the sidebar shows only when 800 pixels stay for the list and the details
  And the top tabs replace it in a narrower window
  And the drawer replaces the tabs below 800 pixels
  And the list keeps its place, the query and the selection
```

```gherkin
Scenario: GH135-AC4 Keep the layout choice
  Given the reader chose the left sidebar in Settings
  When the app starts again
  Then the sidebar shows
  And a stored value that is not valid gives the top tabs
```

```gherkin
Scenario: GH135-AC5 Use the drawer with the keyboard
  Given a window narrower than 800 pixels
  When the reader opens the menu
  Then the drawer shows the three destinations
  And Escape closes it and returns the focus to the menu button
  And a selection closes it and shows the destination
  And a wider window closes it
```

```gherkin
Scenario: GH135-AC6 Open a session from Saved links
  Given a link in the list has a session label
  When the reader selects the label
  Then Sessions is the selected destination and shows the links of that session
  And Back returns to Saved links with the same list
```

```gherkin
Scenario: GH135-AC7 Recognize a link in its row
  Given the list shows links from different sites
  When the reader looks at a row
  Then it shows the site marker, the host, the session, the state and the date
  And one site has the same marker in Saved links and in a session
```

### 2. Flutter mobile

[LinksScreen](../../apps/mobile/lib/src/ui/atode_app.dart) pushes `ArchiveScreen` and `SyncScreen`.
Keep Archive inside Saved links. Keep Sync inside Settings. Add compact navigation with a vertical menu on narrow screens.
Keep the share inbox, pull-to-sync, offline access and native Back.
Test phone rotation, large text, TalkBack, VoiceOver and resume after sharing.

```gherkin
Scenario: GH133-AC13 Keep a shared link available on mobile
  Given a reader has a local library and a saved group
  When the reader shares another link while offline and returns to the app
  Then Saved links shows the new entry
  And Back dismisses the open menu before leaving the destination
  And syncing later preserves the group and the shared link
```

[Issue #136](https://github.com/NakamaDevs/atode/issues/136) builds this slice.

| Mobile part | Behavior |
| --- | --- |
| Destinations | Saved links, Sessions and Settings, in that order, with the icons of the web app. |
| Narrow screen | A bar with a menu button. The button opens the vertical menu from the left. |
| Wide screen | Top tabs from 800 pixels, for example on a tablet or a large phone in landscape. |
| Saved links | The default. It keeps its place and its filter while another destination shows. |
| Archive | A view inside Saved links, with the navigation in view. Back returns to the list. |
| Sessions | The list from [#126](gh-126-app-sessions-view.md). An open session shows inside this destination. |
| Settings | It has one section, Sync, with the sign-in and the connection as before. |
| Row | Site marker, title, host, session, state and date, as on the phone width of the web app. |
| Status lines | The result of the last share and the sync line show below each destination. |

**Width.** The limit of 800 pixels applies to the width divided by the text size of the system.
So a screen of 900 pixels with text of 200% gets the menu, as the web app does at 200% zoom.
Mobile has no left sidebar and no layout choice. A phone in landscape is too low for a sidebar.
A rotation keeps the destination, the open session and the place in the list. A wider screen closes the open menu.

**Back.** This applies to the Back of Android and to the swipe from the left edge on iOS:

1. Back closes the open menu, and the destination stays.
2. Back in a session returns to the place that opened it: the list of sessions, or Saved links after a tap on a session label.
3. Back in the archive returns to Saved links.
4. Back in Sessions or Settings returns to Saved links.
5. Back in Saved links leaves the app on Android. On iOS it does nothing.

**A share.** A share does not change the destination, so it cannot remove text that the person types in Settings.
The status line shows the result. The new link is in Saved links.

**Swipe on a row in a session.** A row in a session has the same swipe actions as a row in Saved links
([#121](gh-121-swipe-link-actions.md)). The same row must not act differently in two places.
On iOS, the first 20 pixels from the left edge belong to Back, also on an open row. A swipe to the right that
starts there goes back and opens no buttons. A swipe that starts farther to the right shows the browsers.
Saved links has no Back on iOS, so a swipe can start at the edge there. A row in the archive has no swipe.
On Android the system takes its Back swipe before the app gets it.

**Limits.** The app has no text search, so the bar has no search field. It shows the reading state but cannot change it.
With text larger than 130%, a row hides the state text and the date. The dot or the icon of the state stays.

**Decisions that the owner can change.** The issue does not settle these three points, so this slice uses these answers:

| Question | Decision | Reason |
| --- | --- | --- |
| Does a tablet get the left sidebar and the layout choice? | No. A wide screen always shows the top tabs. | Tabs are the default of each surface, and a phone in landscape is too low for a sidebar. |
| Does a share open Saved links? | No. The app stays on the current destination and shows the result in the status line. | A change of destination can remove text that the person types in Settings. |
| Can a person mark a link as read on mobile? | No. A row only shows the state. | This slice changes the navigation and adds no action on a link. |

```gherkin
Scenario: GH136-AC1 Show the three destinations
  Given the mobile app on a narrow screen
  When the person opens the menu and selects each destination
  Then the menu closes and the app shows the content of that destination
  And the menu marks only that destination as selected
```

```gherkin
Scenario: GH136-AC2 Match the saved iteration
  Given the saved navigation iteration
  When the contract test compares it with the menu and the tabs
  Then the destinations, the labels, the order and the selected state match
  And the app does not read the iteration at runtime
```

```gherkin
Scenario: GH136-AC3 Close the menu first with Back
  Given the menu is open in Sessions or Settings
  When the person goes back two times
  Then the first Back closes the menu and keeps the destination
  And the second Back shows Saved links
```

```gherkin
Scenario: GH136-AC4 Go back from a session and from the archive
  Given a session that the person opened from its label or from the list of sessions
  When the person goes back
  Then the app shows the place that opened the session
  And Back in the archive shows Saved links
```

```gherkin
Scenario: GH136-AC5 Keep the place after a visit to another destination
  Given a filtered list in Saved links with a place that is not the top
  When the person opens Sessions and Settings and returns to Saved links
  Then the filter and the place in the list are the same
```

```gherkin
Scenario: GH136-AC6 Rotate the phone
  Given a phone with an open session, or with the menu open
  When the person rotates the phone and rotates it back
  Then the session, the destination and the place in the list stay
  And a screen of 800 pixels or more shows the tabs and closes the menu
```

```gherkin
Scenario: GH136-AC7 Use large text
  Given a system text size of 200% or 300%
  When the person opens each destination, a session and the archive in portrait and in landscape
  Then no part of the app overflows
  And the menu shows each full label
```

```gherkin
Scenario: GH136-AC8 Use a screen reader
  Given TalkBack or VoiceOver
  When the person moves through the bar, the menu and a row
  Then each button has a name, and the selected destination says that it is selected
  And the open menu hides the content behind it
  And a row says its title first, then its host and its state
  And its session is a button of its own
```

```gherkin
Scenario: GH136-AC9 Swipe a row in a session
  Given an open session on iOS
  When the person swipes a row to the right from the left edge
  Then the app goes back and shows no buttons
  And a swipe that starts away from the edge shows the browsers
  And a swipe to the left shows Share and Copy link
```

```gherkin
Scenario: GH136-AC10 Recognize a link in its row
  Given links from different sites
  When the person looks at a row
  Then it shows the site marker, the host, the session, the state and the date
  And one site has the same marker in Saved links, in a session and in the archive
```

### 3. Chrome extension

[PopupView](../../apps/chrome_extension/lib/src/popup_view.dart) combines Save, Sessions and Search.
Keep Save, Search and Save all tabs immediately accessible. Use compact controls. Omit the desktop sidebar.
Route Settings to [Options](../../apps/chrome_extension/lib/src/options_view.dart). Keep account controls out of the save flow.
Retain the [manifest commands](../../apps/chrome_extension/web/manifest.json) `save-tab`, `save-all-tabs` and `open-atode`.
Keep context menus, existing completion checks and the encoded destination.
Keep pinned tabs open by default. Preserve both “Keep the tabs open” and “Also close pinned tabs”.

[Issue #134](https://github.com/NakamaDevs/atode/issues/134) builds this slice.

| Popup part | Behavior |
| --- | --- |
| First line | The Atode mark, “Dev” in a local build, the account name, Open Atode and Sign out. |
| Destinations | Saved links, Sessions and Settings, in that order, with the icons of the web app. The strip marks the current view. |
| Save | Save this page, the optional session name and Save all tabs. Both views show them. |
| Search | Both views show the field and its button. A search shows its result in Saved links. |
| Saved links | The default view. Each row has a site marker, the title, the host, the reading state and its session. |
| Sessions | Selecting it reads the sessions. Each row opens its tabs in one window. |
| Settings | Opens Options, or shows the Options tab that is open. The popup view does not change. |

Settings replaces the “Options” button of [GH110-AC11](gh-110-handoff-sign-up.md). It keeps the action `open-options`.
Sign out stays in the first line, as GH110-AC11 requires. It is not in the save part.
The popup keeps no history and no layout preference. Each time it opens, it shows Saved links.
Show a count only when the popup has the complete list. A page of 50 links with more to load has no count.

Use buttons for the destinations, because no address changes. Mark the current one with `aria-current="page"`.
Keep the focus on the control that the reader used. A control that waits uses `aria-disabled`,
because Chrome moves the focus away from a control with `disabled`.
A sign-out removes its own button, so it moves the focus to Saved links.

Options has the heading “Atode settings” and the same sections, controls and order as before.
It has no destination strip: a tab with Options is not the popup.
Take each color from `atode.css`. Both pages follow the system theme.
The extension cannot import an app, so it holds its own copy of the icon paths and the site markers.
A script test compares the copy with the web app.

```gherkin
Scenario: GH133-AC14 Save a Chrome window without losing a tab
  Given a Chrome window contains a pinned tab and a previously saved URL
  When the reader uses Save all tabs in the popup or by shortcut
  Then the session opens at its encoded address with the title Atode
  And the main library keeps one record for the previously saved URL
  And the default behavior keeps pinned tabs and tabs that changed during the save
  And the extension leaves tabs open if it cannot verify completion
```

```gherkin
Scenario: GH134-AC1 Use the three destinations in the popup
  Given the popup shows Saved links
  When the reader selects Sessions
  Then the popup lists the sessions and marks only Sessions as current
  And Save this page, Save all tabs and Search stay one click away
  And Settings opens Options without a change of the current view
```

```gherkin
Scenario: GH134-AC2 Search from Sessions
  Given the popup shows Sessions
  When the reader submits a search
  Then the popup shows the result and marks only Saved links as current
```

```gherkin
Scenario: GH134-AC3 Save all tabs from Sessions
  Given the popup shows Sessions
  When a save of all tabs ends
  Then the popup reads the sessions again and keeps the message of the save
  And a failed read shows Try again and does not repeat by itself
```

```gherkin
Scenario: GH134-AC4 Use the popup with a keyboard
  Given the popup is open
  When the reader moves with Tab and Shift Tab
  Then the focus follows the document order with a visible indicator
  And Enter on a destination, a save or a search keeps the focus on that control
```

```gherkin
Scenario: GH134-AC5 Follow the system theme
  Given the built popup and Options
  When the system theme is light or dark
  Then both pages use the shared colors of that theme
  And their text has a contrast of at least 4.5 to 1
  And neither page scrolls sideways
```

```gherkin
Scenario: GH134-AC6 Match the saved navigation iteration
  Given the saved iteration in design/iterations/navigation/surface.json
  When the extension tests read it offline
  Then the popup has the same destinations, labels and order
  And each popup view selects only its own destination
  And a changed iteration fails the test
  And the extension does not read the file at runtime
```

## Evidence required before delivery

Start with the current entry point against synthetic responses. Record the baseline, failing checks and passing candidate separately.
Compare both wide layouts, phone widths, keyboard focus, real zoom and both system themes.
Check the accessibility tree separately from spoken screen-reader output.
Repeat the web contract against the integrated app with isolated authentication and server tests before shipping.
Run local review, `mise run verify` and the release-specific E2E checks on the delivery revision.
Later require Flutter widget tests, desktop interaction and Maestro on iOS and Android.
Verify Chrome toolbar, context menu, shortcuts and Save All on the exact built extension.
Record the revision, artifact identity, commands, results and gaps for each surface.
Roll back the web changes together. The design requires no data migration.
