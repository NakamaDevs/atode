# Changelog

All notable changes to the Atode desktop app are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those
lines under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.13.2] - 2026-12-28

- macOS: the app and the `.dmg` are signed with a Developer ID, and Apple
  notarized them (#158). The `xattr` command is not necessary for this
  version. macOS can ask one more time for access to the Keychain items.

## [0.13.1] - 2026-12-28

- The reader takes the keyboard focus when it opens, also after a search
  (#151). Escape and "Back" close it and return the focus to the row of the
  selected link.
- The list keeps its place while the reader is open (#151). Before, it could
  go back to the top.

## [0.13.0] - 2026-12-27

- The app has the navigation of the web app: Saved links, Sessions, and
  Settings (#135). The search, the selected link, its details, and the place
  in the list stay after a visit to another part. "Save a link" and "Sync
  now" are in the bar on each part.
- Settings has a choice between top tabs and a left sidebar (#135). The
  sidebar shows only when the list and the details have enough room. A
  window narrower than 800 pixels has a menu button.
- A row shows a marker for the site, the host, the session, the state, and
  the date (#135). The details show the full URL.
- "Sessions" lists the sessions that "Save all tabs" of the extension saved,
  newest first, with the date and the number of links (#126). A session
  shows its links. "Open all", "Archive all", "Rename", and "Remove session"
  change the full session, and the sync sends each change. The view also
  works with no network.
- A row in the list shows the session of the link. A click on the label
  opens that session (#126).

## [0.12.0] - 2026-12-26

- The shared shad theme now reads its corner radius from the same design
  file as the web app (#133).
- A backup writes the links in parts (#94). With 150,000 links the app uses
  at most about 280 MiB during a backup. Before, it used 2,028 MiB, and it
  kept 1,278 MiB after it. The backup files do not change.
- A search with no server takes about 0.1 s with 150,000 links, not 5 s, and
  the app does not keep every link in memory after it (#94).
- The shared link store can search the titles and URLs with no decode of
  each link (#95). This app does not use it yet, so nothing changes for the
  user.
- A save with no connection clears nothing on a link that the server
  already has (#111). The app merges its local copy with the same rule as
  server 0.16.1.
- "Delete account…" at the end of Settings opens the deletion page of
  the server in the browser, also for a self-hosted server.
- "Sign out" ends the sign-in of this computer on the server too (#110).
  Before, the app only deleted its token, and the device stayed in the
  device list.
- The list holds only the links near the screen in memory (#108). With
  150,000 links, the app opens the list from an index and reads a page
  at a time from disk.
- The self-check prints the number of links in the library (#108).
- The list keeps its place (#108). New links from a sync do not move the
  rows, and the next start opens the list at the same link.
- The links of a first sync show while the sync runs (#108).
- The link store reads a link from its own line, not from its full file
  (#108). A sync page of 500 links that the store already has takes about
  20 ms for this step, not 1.2 s, with 150,000 links.
- The link list answers at once after a far scroll in a large library
  (#108). Each row now has the same height, so the app builds only the
  rows that it shows. Before, it built every row that the scroll passed:
  that could stop the app for minutes and use many gigabytes of memory.
- The rule that makes the attribute filter JSON is now in `atode_core`,
  so the web app uses the same rule (#99). The filter works as before.
- Search and filter all links on the server (#97). The search reads the
  title, the URL, the tags, the summary, the note, the highlights, and the
  article text. The Filters panel has tags, highlights, article text,
  source, a saved date range, and one `customAttributes` filter, such as
  `goodlinks.fields.author` with `Ada`. "Show more" reads the next page.
  The app keeps the last search and filters. Without a sign-in, or when
  the server does not answer or is older than `link.find`, the list comes
  from this Mac with the title and URL search, and a note says so.
- The list cache compares the size and the time of a link file before
  and after it reads the file (#77). Before, a second program that wrote
  the file again with the same size during the read was not seen.
- The generated `atode_client` has the new `omit` option of
  `link.changes` (#77). The desktop app does not use it, so nothing changes for the
  user.
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.
- A restore of a backup from before this rule keeps each article and adds
  no second link (#102).

## [0.11.0] - 2026-12-15

- The backup can go to a folder that you choose (#71): "Choose folder…" in
  the Backup section. Choose a folder that Google Drive for desktop or
  iCloud Drive syncs, and that app uploads the backups. "Use iCloud
  Drive" goes back to the default. A chosen folder that is not there
  stops the backup and keeps the older ones. "Restore…" lists the backups
  of the chosen folder.
- The backup keeps the article text of each link, in `articles/` (#41
  step 3). If the app cannot read the article texts, the backup still
  writes the links.
- The app keeps each link in one of 256 bucket files, not all links in
  one file (#77). With 150,000 links a save writes in 62 ms; it was
  3.1 s. The app reads the library one time at its start, about 4 s
  with 150,000 links. After that the list and the search read only the
  bucket files that changed. The first start after the update moves the
  links of the old file, about 16 s for 150,000 links. The sign-in and
  the unsent changes stay. Update the CLI and the MCP server too: an
  older version shows no links in a moved profile.
- A sync applies each page of the server when it comes and saves its
  place, so a stopped first sync continues.
- A backup has the same records as before.

## [0.10.0] - 2026-12-15

- The `atode_client` comment of `link.putAttributes` says that the server
  merges the `atode` namespace (#83). The client code does not change.
- The reader gets the article text of a link from the server when it
  opens (#73 step 3). It shows "Loading the article text…" first. When
  there is no text it says why: no text on the server, no sign-in, a
  server with no article text, or a failed call with "Try again". The app
  keeps the last 20 texts in memory only.
- "Open link" opens only an absolute `http` or `https` URL (#30). Other
  URLs, such as a file path or a text that starts with `-`, open nothing.
- The reader sorts highlights by time in one form, and puts highlights
  with no time last (#73). Before, one highlight with no time could
  leave the others out of order.
- Two Macs that change the note or the highlights of one link before they
  sync keep the work of both (#82). The later change of each highlight
  wins, and the later note wins. A deleted highlight leaves a small mark,
  so a sync does not bring it back. A mark goes away after 90 days.
- The app sends its build, `desktop/<version>`, with each sync pull and
  with the server check (#77). A server with a minimum client version
  refuses a pull with no build.
- The app builds with the `atode_client` that has the `article` endpoint
  (#41 step 3). The reader calls it (#73 step 3).

## [0.9.0] - 2026-12-15

- The reader makes highlights (#73). Select text in the article, then
  press Command-Shift-H or the highlighter button. Each of your
  highlights has "Note…" and "Delete". GoodLinks highlights say "From
  GoodLinks" and stay as they are. Your highlights go into the `atode`
  namespace and sync with the note. The app has no source of article
  text yet, so this works when a source gives the text.

## [0.8.0] - 2026-12-15

- The reader has a note and tags for each link (#73). "Write a note"
  keeps a note of up to 4,000 characters in the `atode` namespace of the
  link, and the GoodLinks data does not change. "Add a tag" and the × of
  a tag change the tags. The note syncs with a server of version 0.13.0
  or later. With an older server, the note waits, the status line says
  so, and the other changes still sync.

## [0.7.0] - 2026-12-15

- The list and the reader work from the keyboard (#73). In the list, Down
  or `j` and Up or `k` move the selection, and Return opens the reader. In
  the reader, Escape closes it, Command-= and Command-- change the size,
  and Command-F finds words in the title, the summary, the highlights, the
  notes, and the article text. Return and Command-G go to the next match,
  and Shift-Return and Command-Shift-G to the previous one.

## [0.6.0] - 2026-12-15

- The app builds with `atode_mcp` 0.4.0 (#69). The desktop app does not
  run the MCP server, so it does not change.
- The app uses `atode_cli` 0.7.0 (#41). Its GoodLinks import reads every
  link of a large library. The desktop app does not import from GoodLinks,
  so it does not change what it does.
- "Read" in the details pane opens the reader (#73). It shows the title,
  the author, the word count, the reading time, the summary, and the
  GoodLinks highlights and notes of the link. The article text shows when
  a source has it; the app has no source for it yet. Set the font, the
  size, the width, and light or dark in the reader. The app keeps them.

## [0.5.0] - 2026-12-15

- "Restore…" in the backup section brings the links of a backup back into
  the account (#72). It lists the backups in iCloud Drive, or opens any
  backup folder, and shows the plan before it writes. Then the app syncs.
  A restore never deletes a link and never makes a second copy of one.
- When the app is signed in, it reports each backup to the server, good or
  failed (#71). The report has the time, the result, the link count, the
  folder name, and the SHA-256 of `links.json`, and no link data. A reason
  shows the home folder as `~`. A report that fails does not change the
  backup. A server without the report method refuses the call, and the
  backup stays good.

## [0.4.0] - 2026-12-14

- Scheduled backup to iCloud Drive on macOS (#71). Settings has a switch,
  "Every day" or "Every week", "Back up now", the place, and the result of
  the last backup. Each backup is a folder in `iCloud Drive/Atode Backups`
  with `links.json`, which holds each stored link record as it is, and
  `manifest.json`, which holds the size and SHA-256 of each file. The
  newest 7 backups stay. A failed backup keeps the older ones. The app
  makes a due backup only while it runs.
- The Archived tab deletes links (#69). Each row has Delete and a check
  box. "Select all" and "Delete selected" delete many links in one action.
  The app asks first and says how many links go. A delete cannot be
  undone. The other devices drop the links at their next sync.
- The shared client package can now send its server calls through an HTTP
  client that the app selects (#21). Only the mobile app uses that. This
  component does not change what it does.
- The Serverpod client is 4.2.0, from 3.4.13 (#63). The behavior does not
  change.
- Links from the server carry `customAttributes` (#41). The app does not
  show or change them yet.

## [0.3.0] - 2026-12-14

- The app ID is now `com.nakamadevs.atode.desktop` on macOS and Linux, the
  owner's choice of 2026-12-14 (#59). 0.2.0 used
  `dev.nakamadevs.atode.desktop`. The links and the sign-in stay. After the
  update, macOS can ask for the login password once for each Keychain
  item: Atode for `desktop`, and the bundled `atode` for `mcp`. Choose
  Always Allow. If the app shows the sign-in, sign in once. The Linux `.desktop` entry now matches the window by this ID.

## [0.2.0] - 2026-12-14

- The screens use shad and the Atode theme (#60): zinc with a cyan accent,
  the luma style, and the Inter font. The app shows the light or the dark
  theme as the system setting says. The functions of the app are the same.
- Inter is in the app with its license (OFL 1.1). The app never gets a font
  from the network.
- The text in the details and the set-up line has no menu on a right-click
  now. Select it with the mouse, and copy with the keyboard.

## [0.1.0] - 2026-12-12

- The first desktop app for macOS and Linux (#30): sign in in the browser or
  with a token, read, search, save, mark read or unread, and archive links,
  offline too. It syncs at start, on focus, 2 s after a change, and every 5
  minutes.
- The token stays in the login Keychain on macOS and in the Secret Service
  on Linux.
- The settings show the local MCP server: the bundled `atode` binary, its
  set-up line for Claude Code, its sign-in, and the switch that turns it off.
- Packages: an unsigned `.dmg` for Apple Silicon, and a `.deb` and a
  `.tar.gz` for Linux x64.
