# Changelog

All notable changes to the Atode Chrome extension are recorded here. The
format follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/),
and the versions follow [Semantic Versioning](https://semver.org/). Each
change adds a `- ` line under `[Unreleased]`. The release workflow moves those
lines under the new version. See `docs/specs/release-workflow.md`.

## [Unreleased]

- `mise run extension:video-states` captures the real states of the extension
  for the product video (#170). The extension code does not change.

## [0.17.0] - 2026-12-28

- The options page names the data that goes to the server, above "Sign in",
  and links to the privacy policy (#132).
- A new sign-in or token needs an `https` server (#132). Plain `http` works
  only for a server on the same computer, as in the CLI. A browser that is
  signed in to an `http` server stays signed in.
- `mise run extension:store-images` makes the Chrome Web Store screenshots and
  promo tiles from the Store ZIP (#84, #132). The extension code does not
  change.

## [0.16.0] - 2026-12-27

- A Store publish run links its `chrome-web-store` deployment to the public
  Chrome Web Store listing (#127). The extension code does not change.
- The shared stylesheet includes the same navigation tokens as the web app
  (#133). The popup keeps its save actions.
- The popup has the destinations of the web app: Saved links, Sessions, and
  Settings (#134). Settings opens the options page and replaces the "Options"
  button. "Save this page", "Save all tabs", and the search show in both
  views.
- The popup and the options page have the look of the web app in both themes:
  icons, site markers, reading states, sessions, and counts (#134). The
  options page has the heading "Atode settings".
- The popup keeps the keyboard focus on the control that you used (#134).
- The navigation contract test reads only the saved iteration in `design/`
  (#143). Nothing changes for the user.
- A local build (`mise run extension:build` or `extension:build:dev`) has the
  name and the tooltip "Atode Dev", an orange icon, and "Dev" next to the
  heading of the popup and the options page (#131). The GitHub release ZIP and
  the Chrome Web Store ZIP keep the name and the tooltip "Atode" and the teal
  icon.
- The tests use `test` 1.34.0 (#128). The extension code does not change.
- The shared packages can list the sessions of a local copy (#126).
  Nothing changes for the user.

## [0.15.0] - 2026-12-23

- "Search" next to the search field runs the search, as Enter does (#103).
  An empty field shows the newest links again.
- A click on the Atode button opens the popup and saves nothing (#101).
  "Save this page" in the popup saves the page. The right-click items and
  the shortcut save with one action, as before.
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.

## [0.14.1] - 2026-12-22

- The shared link store can search the titles and URLs with no decode of
  each link (#95). This app does not use it yet, so nothing changes for the
  user.
- The shared merge rule keeps the fields of a link when a later save has
  them empty (#111). The extension does not merge links itself, so a save
  that waited is safe with server 0.16.1 or later.
- The built JavaScript names each Chrome function that it calls, such as
  `chrome.tabs.query` (#123). So the review of the Chrome Web Store can find
  the use of each permission. Nothing changes for the user.

## [0.14.0] - 2026-12-19

- After a sign-in, the options page links to the deletion page of the
  server.
- The token form on the options page is now the last option, in a closed
  section "Use an API token instead" (#110).
- The first line of the popup has the name of the account, "Options", and
  "Sign out" (#110). With a pasted token it says "Signed in with an API
  token".
- "Sign out" replaces "Turn off sync" for a pasted token (#110). It removes
  the token from the browser.
- The options page no longer says that links stay in the browser without a
  server (#110). It says that a save waits in the browser before the sign-in.
- "Save all tabs" saves each web tab of the window, pinned tabs too, as
  one session (#109). A session is a tag, `session:` and a name. With no
  name, it is the local date and time. A link that was saved before keeps
  its data and gets the tag.
- After the save, the session opens in the Atode web app and the saved
  tabs close. A tab that was not saved, or that shows another page since,
  stays open, and so do pinned tabs. Options keep all tabs open, or close
  the pinned tabs too. When the web app does not open, all tabs stay open.
- "Sessions" lists the sessions of the account and opens one in a new
  window. "Open Atode" and "Open session" show the web app, in the Atode
  tab that is open or in a new one.
- An option makes a click on the Atode button save all tabs. The default
  click saves one tab, as before.
- The right-click menu of the button has "Save this tab", "Save all
  tabs", and "Open Atode".
- Keyboard shortcuts: `Ctrl+Shift+P` (`Command+Shift+P` on macOS) saves
  this tab, as Pocket did. `Alt+Shift+1`, the key of OneTab, saves all
  tabs. Change them at `chrome://extensions/shortcuts`.
- The `tabs` permission replaces `activeTab`, because a session needs the
  address of each tab. Chrome describes it as "Read your browsing
  history". The extension reads the tabs only for a save, and it does not
  read the history.
- The Store copy in `store/` describes 0.13.0 (#84): the server holds the
  list and the search, a save waits in the browser only until it reaches
  the server, and the popup keeps a copy of at most 50 links after the
  sign-in. A test refuses copy that says links stay in the browser or
  that the extension works with no account.

## [0.13.0] - 2026-12-15

- The release now builds with `mise run extension:release`. It attaches the
  Store ZIP and one `SHA256SUMS` for the GitHub ZIP and the Store ZIP
  (#84). The task fails when the two ZIPs do not hold the same build. The
  GitHub ZIP keeps its key.
- `mise run extension:store-zip` writes the Chrome Web Store ZIP, without the
  manifest `key`, and its `SHA256SUMS` to `build/store/` (#84). It fails
  closed on version drift, forbidden files, secrets, remote code, and a
  permission or URL without a reason in `store/permissions.json`.
  `mise run extension:store-verify` checks a ZIP and changes nothing. The
  GitHub ZIP keeps its key, so the unpacked ID does not change.
- `store/listing.md`, `store/privacy-practices.md`, and
  `store/test-instructions.md` draft the Chrome Web Store listing, the
  privacy answers, and the reviewer note (#84). A test keeps the listing
  name and short description equal to the manifest.
- The extension keeps no link library (#77). The popup reads the newest
  links from the server, 50 at a time, with a "More" button. It works the
  same with 150,000 links as with 20.
- The popup has a search field. The server searches titles and URLs.
- A save goes to the server at once. With no connection, or with no
  server, it waits in the browser and goes later. The popup says how
  many saves wait.
- "Mark read", "Mark unread", and "Archive" need a connection.
- The first start after the update removes the links that an older
  version kept in the browser. Changes that the old sync did not send go
  to the server first.
- The extension does not ask for `unlimitedStorage`.
- The local MCP server, the CLI, and the other apps do not change.
- The `atode_client` comment of `link.putAttributes` says that the server
  merges the `atode` namespace (#83). The client code does not change.
- `atode_core` merges the `atode` namespace of a link by highlight
  (#82). This component does not write the namespace, so nothing changes
  for the user.

## [0.12.0] - 2026-12-15

- The extension sends its build, `chrome-extension/<version>`, with each
  sync pull and with the server check (#77). A server with a minimum
  client version refuses a pull with no build.
- The extension keeps a library of 150,000 links (#76). It asks for
  `unlimitedStorage`, which shows no new warning on install, and it keeps
  each link under its own key. The first start after the update moves
  the links of the old single value. A sync applies each page of 500
  links when it comes and saves its place, so a stopped sync continues.

## [0.11.0] - 2026-12-15

- The popup only archives (#69). It has no Delete button. Delete archived
  links in the web app, the desktop app, the mobile app, or with
  `atode delete`. The extension drops them at its next sync.
- The shared client package can now send its server calls through an HTTP
  client that the app selects (#21). Only the mobile app uses that. This
  component does not change what it does.
- The Serverpod client is 4.2.0, from 3.4.13 (#63). An HTTP error from the
  server and a network failure are now different error types. The behavior
  does not change.
- The local copy keeps `customAttributes` of each link from the server
  (#41). The app does not show or change them yet.

## [0.10.0] - 2026-12-14

### Changed

- The popup and the options page have the shadcn/ui look of the Flutter apps
  (#65): zinc with the cyan accent, radius 5.8 px, Inter, and the luma style.
  They now follow the dark setting of the system too. Inter is in the
  extension, so the zip is about 1 MB larger. The permissions do not change.

## [0.9.0] - 2026-12-12

### Added

- A development build for `sentry local` (#36):
  `mise run extension:build:dev` writes `build/extension-dev/`, which
  reports uncaught errors of the service worker, the popup, and the options
  page to `http://127.0.0.1:8969`. It needs no new permission. The release
  build does not change, and its check fails if it holds the reporter.

## [0.8.0] - 2026-12-10

### Added

- "Sign in" on the options page (#53): it opens the sign-in page of the
  server in a browser window. The person signs in with a passkey, or with
  GitHub and then "Allow". The person copies no token. The window is a page
  of the server, so it can use a passkey.
- The options page shows "Signed in as <name> (Chrome on <system>)" and
  "Sign out". "Sign out" ends the device on the server.
- The `identity` permission, for that browser window. The manifest has a
  `key`, so the extension ID is the same on every computer
  (`hcmmleoimidfhekojfiemiehkocohfod`). The server accepts the redirect of
  this ID only.

### Changed

- The token field is now under "Use a token instead". It works as before.
- The extension ID of an unpacked install changes with this version,
  because of the `key`. Chrome keeps the settings and the local links by
  ID, so the new build starts empty. Before the update, let the old build
  sync ("Sync now"). Then remove the old entry in `chrome://extensions`,
  load the new build, and sign in again.

## [0.7.0] - 2026-12-10

### Changed

- Sign in once (#54): the extension trades the pasted token for a device
  session. The refresh token is in `chrome.storage.local` and the access
  token (1 hour) in `chrome.storage.session`. The pasted token works one
  time. An installed extension trades its token at its next sync. An
  extension that is not used for 30 days is signed out.
- The options page does not show the stored token any more. It says that
  the browser is signed in, and a save with an empty token keeps the
  sign-in (#54).

## [0.6.1] - 2026-12-10

### Changed

- The link store, the sync loop, the saver, and the sync settings are now in
  the shared package `packages/atode_local`, for the mobile app (#17). The
  extension keeps the badge and the tab code. The storage keys and the
  stored JSON do not change, so an installed extension keeps its links, its
  queue, and its token. No behavior changes.

## [0.6.0] - 2026-12-10

### Changed

- When the server refuses one change in a sync, the other changes still
  sync. The extension finds the refused change, drops it from the queue, and
  keeps the link here as it is. The popup says "1 link could not sync". A
  new change of that link tries again, and the count clears when the server
  sends that link (#38).

## [0.5.0] - 2026-12-09

### Changed

- `package:atode_client` also exports `UuidValue`, for the web app (#12).
- When your account on the server is full, the popup says "Sync failed: the
  account is full" with the limit of the server. The links you saved stay in
  the extension, and go to the server after you delete links to make room
  (#40).
- A sync sends your deletes before your new links, so a delete makes room
  for them in a full account (#40).
- A save or a popup change waits 2 s for more of them, at most 10 s, and
  then syncs once. Three saves in a row make one sync, not three (#38).
- When the server or its proxy answers "too many requests" (429), sync waits
  a random time, longer after each 429 in a row and at most 5 minutes, and
  keeps every unsent change. The popup shows "Sync waits: too many requests"
  and the time of the next try. The extension now asks for the `alarms`
  permission, for a wait longer than 25 s (#38).
- A long sync sends its first 10 calls at once, then waits 1 s before each
  later call, to stay under the proxy limit of about 1 call each second.
  `package:atode_client` adds `CallPacer` for this (#38).
- The options page suggests `https://atode.nakamadevs.com/` as the server
  URL when none is stored. A stored URL, such as the old
  `https://atode-hdd.exe.xyz/`, stays and keeps working (#31).

## [0.4.0] - 2026-12-08

- Sync read, archive, tags, favorite, and deletes with your Atode server, not
  only new links. When two clients change the same field before they sync,
  the later change wins (M11, #7).
- A link you delete stays deleted, also after the server URL changes or the
  sync starts over (M11, #7).
- The extension needs a server with `link.update` and `link.changes` (server
  0.3.0 or later). With an older server the sync fails; local saves still
  work (M11, #7).
- The first sync after the update sends every local link once, so read and
  archive changes made with 0.3.0 or older reach the server (M11, #7).
- The generated Atode client (`packages/atode_client`) has the M8 account and
  client endpoints. The extension does not call them yet.
- The generated client has `account.recentLinks` for the web app (#12). The
  extension does not call it.

## [0.3.0] - 2026-12-07

- Add the Atode icon: a white bookmark ribbon on a teal rounded square, in the
  toolbar and next to "Save to Atode" in the context menu.
- `mise run icons:build` renders the 16, 32, 48, and 128 px PNGs from
  `icon/atode.svg` with resvg 0.50.0.

## [0.2.0] - 2026-12-07

- Sync the links you save with your own Atode server: new links go both ways.
  Local saves still work with no server, no network, or a wrong token.
- Add the options page for the server URL and the API token, with "Connected.",
  "The server refused the token.", and "Could not reach the server.".
- The popup shows "Synced at HH:MM." or "Sync failed: <reason>." and a
  "Set up sync" link while sync is off.
- A sync runs after a save that creates a link, when the popup opens, after
  you save settings, and when the worker starts.
- Read state, archive state, tags, and deletes stay in this browser (#7).

## [0.1.0] - 2026-12-07

- First release: save the current page or a link to a list in
  `chrome.storage.local`, from the toolbar popup or the "Save to Atode"
  context menu.
- The popup lists unarchived links, newest first, with open, mark read or
  unread, archive, and delete.
- Permissions are `storage`, `contextMenus`, and `activeTab` only. Pages that
  are not `http` or `https` are refused.
