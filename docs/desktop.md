# The Atode desktop app

The desktop app (#30) reads and manages your saved links in a window on
macOS or Linux. It works offline, and it syncs when the network is back.
It also holds the local MCP server, so an assistant on the same computer
can search your links. The spec is
[specs/gh-30-desktop-app.md](specs/gh-30-desktop-app.md).

The app ID is `com.nakamadevs.atode.desktop` on macOS and Linux.

Windows is not supported in v0.3. It is the milestone `Desktop app v2`.

## Install on macOS

1. Download `Atode-<version>-macos-arm64.dmg` from the `desktop-v<version>`
   release. It is for Apple Silicon only.
2. Open the `.dmg`, and drag `Atode` to `Applications`.
3. The app is **not signed with a Developer ID and not notarized**. So
   Gatekeeper blocks the downloaded copy. Remove the quarantine mark one
   time, then open the app:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Atode.app
   ```

Check the download with `SHA256SUMS` of the release first.

### Update from 0.2.0 or earlier

Version 0.3.0 has the owner's app ID `com.nakamadevs.atode.desktop`
(#59). Earlier versions used `dev.nakamadevs.atode.desktop`. Quit Atode,
and replace the app with the new one. Your links and your sign-in stay:
the sign-in is the login Keychain item with the service
`dev.nakamadevs.atode` and the account `desktop`, and that does not
change.

The app has no Developer ID signature, so macOS can ask for your login
password once for each Keychain item that a new build reads. Atode asks
for the `desktop` item. The bundled `atode` (the MCP server) can ask for
the `mcp` item, also when an MCP client starts it. Enter the password and
choose **Always Allow** each time. If you choose **Deny**, or the app shows
the sign-in screen, sign in once. There is no old item to remove.

### Update from 0.10.0 or earlier

Those versions keep all links in one file, `atode.links.v1.json`. The first
start of a new version moves the links to 256 bucket files, then makes the
index `links.index`. Your links, your sign-in, and your unsent changes
stay.

1. Wait until the status line shows that everything is synced. Then quit
   Atode.
2. Copy the profile folder, so you can go back:

   ```sh
   cp -Rp ~/Library/Application\ Support/atode/desktop ~/atode-desktop-before-update
   ```

3. Replace the app, and open the new one. The window can be empty or not
   answer while the links move. Let it finish.

**Do not open the old version on a moved profile.** It shows no links, and
its next sync clears the list of unsent changes without sending them. To go
back, quit Atode, put the copied folder back, and open the old version.

Version 0.3.0 and earlier do not keep the GoodLinks data of a link. After
the update, a link that was already there gets this data only when it
changes on the server. To get it for all links, sync, sign out, and sign in
again: the next sync then reads every link again. Do this before the first
backup, because a backup holds what this computer has.

## Install on Linux

The packages are for Linux x64. The app needs GTK 3, and a Secret Service
(GNOME Keyring or KWallet) for the token.

On Debian or Ubuntu:

```sh
sudo apt install ./atode-desktop_<version>_amd64.deb
atode-desktop
```

The package puts the app in `/opt/atode-desktop`, adds `atode-desktop` to
`/usr/bin`, and adds Atode to the application menu. It depends on
`libgtk-3-0t64` (or `libgtk-3-0`), `libegl1`, `libgles2`, and `libsecret-tools`.

On another distribution, unpack `atode-desktop-<version>-linux-x64.tar.gz`
and run `atode-desktop` in it. Install GTK 3, EGL and GLES 2 (`libegl1` and `libgles2`, or `libglvnd`), and `secret-tool` (package
`libsecret` or `libsecret-tools`) yourself.

`atode-desktop --self-check` opens the window, reads the profile, runs the
bundled `atode --version`, and exits with 0 when all of it works.

## Look, font, and licenses

The app draws its screens with [shad](https://github.com/serverpod/shad)
and the Atode theme of `packages/atode_theme` (#60,
[specs/gh-60-shad-ui.md](specs/gh-60-shad-ui.md)). It shows the light or
the dark theme as the system setting says.

The font is Inter. Its files are in the app, so the app never gets a font
from the network, and it sends no request to Google. Inter has the SIL
Open Font License 1.1. The license text is in the app at
`flutter_assets/packages/atode_theme/fonts/OFL.txt`.

To select text in the details or the set-up line, drag over it, and copy
with the keyboard.

## Sign in

Select **Sign in**. Your browser opens the sign-in page of the server, as
for the CLI ([client-sign-in.md](client-sign-in.md)). The app is the client
`atode-desktop`, and the device list shows it as "Desktop on macOS" or
"Desktop on Linux". On a computer with no browser, select **Use a token
instead**, and paste a token that you made in the web app.

The app keeps its sign-in in the login Keychain on macOS, and in the Secret
Service on Linux. It never writes a token to a file or a log. With no
Secret Service on Linux, the sign-in fails with a message that names it,
and the app keeps no token.

The app is the profile `desktop` of the CLI: its links are in
`~/Library/Application Support/atode/desktop` on macOS and in
`~/.local/share/atode/desktop` on Linux. `ATODE_HOME` moves the folder.
Sign out keeps the links on the computer.

## Sync

The app syncs at start, when its window gets focus, 2 seconds after a
change, and every 5 minutes. A link that the server does not have yet shows
"Not synced". The status line at the bottom shows the last sync result.

## Search and filters

The search field and the **Filters** button find any link of the account
on the server (#97):

- The search reads the title, the URL, the tags, the summary, the note,
  the highlights, and the first 100,000 characters of the article text.
  A word finds each word that starts with it, in any letter case: `trai`
  finds "trains". Each word must match.
- **Filters**: tags (each one must be on the link), highlights, article
  text, source, the saved date range (`YYYY-MM-DD`; the "before" day is
  not in the range), and one attribute. The attribute is a path in
  `customAttributes` and a value, for example `goodlinks.fields.author`
  and `Ada`. A value such as `1200`, `true`, or `"1200"` is read as JSON;
  any other value is text.
- The Unread, Read, and Archived tabs apply to the results.
- "Show more" reads the next 50 links.
- The app keeps the last search and filters for the next start.

With no search and no filter, the list comes from this Mac, as before. A
result shows the copy of the link on this Mac, so a change that waits for
the next sync shows at once. When the app is not signed in, or the server
does not answer, the list also comes from this Mac: the search then reads
only titles and URLs, the other filters are off, and a note says so. The
server needs `link.find`, which comes with the first server release after
0.15.0 that has #97.

## Backup to iCloud Drive or a folder (macOS)

Settings has a backup section (#71). Turn on the switch, and pick
"Every day" or "Every week". While the app runs, it checks at start and
then each hour. When the last good backup is older than the interval, the
app syncs and then writes a backup. "Back up now" writes one at once.

The place is `iCloud Drive/Atode Backups`, which is
`~/Library/Mobile Documents/com~apple~CloudDocs/Atode Backups`. The system
uploads the files to iCloud. When iCloud Drive is off on the Mac, the app
says so and writes nothing.

"Choose folder…" puts the backups in another folder: `Atode Backups` in
the folder that you choose, or that folder when it already has the name
`Atode Backups`. Choose a folder that Google Drive for desktop or iCloud
Drive syncs, and that app uploads the backups, with no Google account in
Atode. "Use iCloud Drive" goes back to the default. The backups in the
old place stay. When the chosen folder is not there, for example a disk
that is not connected, the backup fails with "The backup folder … is not
there." Atode never makes the chosen folder, and it does not write to
iCloud Drive in its place. Atode does not see when Google Drive or iCloud
finishes the upload.

Each backup is a folder `atode-backup-<UTC time>-desktop-macos` with two
files:

- `links.json`: each stored link record as it is, sorted by the normalized
  URL.
- `manifest.json`: the format version, the time, the app version, the link
  count, and the size and SHA-256 of `links.json`.

Check a backup with no Atode code: `shasum -a 256 links.json` must give
the `sha256` in `manifest.json`. The newest 7 backups stay. A failed
backup keeps the older ones. A closed app makes no backup; the next start
makes the one that is due. The format is in
[gh-71-cloud-backup.md](specs/gh-71-cloud-backup.md).

When the app is signed in, it tells the server the result of each backup.
The report has the time, good or failed, the link count, the folder name,
and the SHA-256 of `links.json`. It has no link, title, or URL. A reason
shows the home folder as `~`. The Backups section of the web app shows the
last report of each device. A report that fails does not change the
backup.

## The reader

"Read" in the details pane opens the reader of the link (#73). It shows
the title, the author, the word count, the reading time, the summary,
and the GoodLinks highlights with their notes, from the GoodLinks data of
an import (#41). A link with no GoodLinks data shows only its own fields.

The reader gets the article text from the server when it opens (#73
step 3). It shows the facts at once and "Loading the article text…" in
the place of the text. The server keeps the text that a GoodLinks import
sends (#41). The app keeps the last 20 texts in memory, and it writes no
text to disk. When there is no text, the reader says why:

| The reader says | Why |
|---|---|
| Atode has no text of this article. Open the link to read it. | The server has no text for the link |
| Sign in to read the article text in Atode. | The app is not signed in |
| The server has no article text yet. Open the link to read it. | The server is older than the `article` endpoint |
| The article text did not load. | No network, or a server error. **Try again** asks again |

"Open" in the details pane opens the page in the browser.

The bar of the reader sets the font (Sans, Serif, Mono), the size (14 to
26 points), the width (Narrow, Medium, Wide), and the theme (Like the
app, Light, Dark). The app keeps them in the profile. "Back" closes the
reader, and the link stays selected. The spec is
[gh-73-desktop-reader.md](specs/gh-73-desktop-reader.md).

| Where | Key | Action |
|---|---|---|
| List | Down, `j` | Select the next link |
| List | Up, `k` | Select the previous link |
| List | Return | Open the reader |
| Reader | Escape | Close the reader |
| Reader | Command-F | Find in the text |
| Reader | Return, Command-G | The next match |
| Reader | Shift-Return, Command-Shift-G | The previous match |
| Reader | Command-= and Command-- | A larger or smaller text |
| Reader | Command-Shift-H | Highlight the selected article text |

The list keys act after a click on a link. A key in the search field of
the list types in the field. The search of the reader reads the title,
the summary, the highlights, the notes, and the article text, with any
case. It shows "N of M", or "No match".

### Notes and tags

Under the summary, the reader shows the note of the link and its tags.

- "Write a note" or "Edit note" opens the note. "Save" or Command-Return
  keeps it, and "Cancel" or Escape closes it with no change. An empty
  note removes the note. A note has at most 4,000 characters.
- Type a tag in "Add a tag" and press Return. The × next to a tag
  removes it. A list is a tag: Atode has no other kind of list.

The note goes into the `atode` namespace of `customAttributes`. Atode
never changes the `goodlinks` namespace. The note is saved on the Mac
first, and the next sync sends it with `link.putAttributes`. A server
before 0.13.0 does not know that call. The note then waits, and the
status line says "Synced. Notes wait for a newer server." The other
changes still sync. The tags sync as before.

When two devices change the note or the highlights of one link before
they sync, both keep the work of both (#82). The later change of each
highlight wins, and the later note wins. A deleted highlight leaves a
mark with its id and time, so a sync does not bring it back. A mark goes
away after 90 days. The spec is
[gh-82-atode-attributes-merge.md](specs/gh-82-atode-attributes-merge.md).

### Highlights

The article text in the reader is selectable. Select text with the
mouse, then press Command-Shift-H or the highlighter button in the bar.
The app adds a highlight with the selected text, 1 to 2,000 characters.
Each highlight that you made has "Note…" and "Delete". A GoodLinks
highlight says "From GoodLinks", and the app does not change it. The
highlights come oldest first.

Your highlights go into the `atode` namespace with the note, and they
sync in the same way. You can make a highlight only in a link that has
article text on the server.

## Restore from a backup (macOS)

"Restore…" in the backup section opens the restore view (#72). It lists
the backups in the backup place, newest first, with the time,
the device, and the link count. "Open a backup folder…" takes any other
backup folder, such as one of `atode backup`. A restore needs a sign-in,
because it writes to the account on the server.

After the choice, the view checks the backup against its manifest, reads
the account, and shows the plan: Add, Merge, Same, and the links that the
account deleted, which stay deleted. It writes nothing yet. "Restore N
links" writes the plan, and then the app syncs. A restore never deletes a
link and never makes a second copy of one. The rules are the same as for
`atode restore`; see [Backup and restore](cli.md#backup-and-restore).

## The local MCP server

The app holds the `atode` binary of the CLI: at
`Atode.app/Contents/Resources/bin/atode` on macOS, and at
`/opt/atode-desktop/bin/atode` on Linux. **Settings** shows:

- the switch **Let assistants on this computer use Atode**. Off writes
  `mcp_enabled: false` into the settings of the profile `mcp`, and then
  `atode mcp serve` stops at once with exit code 1 ([mcp.md](mcp.md)).
- the line that adds the server to Claude Code, with a copy button. On
  macOS:

  ```sh
  claude mcp add atode -- "/Applications/Atode.app/Contents/Resources/bin/atode" mcp serve
  ```

- whether the profile `mcp` is signed in, and a button that runs its
  sign-in in the browser. The MCP server has its own sign-in: the app never
  reads its token.

## Build it

Flutter 3.50.2 comes from the pin in `apps/desktop/mise.toml`. The root
`mise run verify` does not use it.

```sh
mise run desktop:check            # analyze, format, widget tests
mise run desktop:package:macos    # build/desktop/Atode-<version>-macos-arm64.dmg
mise run desktop:package          # on Linux x64: .deb, .tar.gz, SHA256SUMS
```

The release workflow runs both package tasks: the Linux one on
`ubuntu-latest`, the macOS one on the `xcode-27` image with Xcode 27.2
(#68).

## Sign the macOS app (owner step)

Signing needs your Apple Developer Program membership. Nothing in the
repository holds a certificate or a key. When you are ready:

1. In the Apple Developer site, make a **Developer ID Application**
   certificate. Export it with its private key from Keychain Access as a
   `.p12` file with a password.
2. In App Store Connect, make an API key for notarization (Users and
   Access, Integrations, Team Keys, role Developer). Keep the `.p8` file,
   the key ID, and the issuer ID.
3. Add these secrets to the repository (Settings, Secrets and variables,
   Actions): `APPLE_DEVELOPER_ID_P12` (the `.p12` as base64),
   `APPLE_DEVELOPER_ID_P12_PASSWORD`, `APPLE_TEAM_ID`,
   `APPLE_NOTARY_KEY_P8` (the `.p8` as base64), `APPLE_NOTARY_KEY_ID`,
   and `APPLE_NOTARY_ISSUER_ID`.
4. Tell the agents that the secrets are there. Then the macOS job can sign
   the bundled binary and the app with the hardened runtime, notarize the
   `.dmg` with `xcrun notarytool submit --wait`, staple it with
   `xcrun stapler staple`, and check it with `spctl -a -vv`. The same
   secrets then sign the CLI and the Alfred binary.

To sign one build by hand on your Mac, with the certificate in your
login Keychain:

```sh
codesign --force --options runtime --timestamp \
  --sign "Developer ID Application: <name> (<team id>)" \
  Atode.app/Contents/Resources/bin/atode
codesign --force --options runtime --timestamp \
  --sign "Developer ID Application: <name> (<team id>)" Atode.app
hdiutil create -volname Atode -srcfolder Atode.app -format UDZO Atode.dmg
xcrun notarytool submit Atode.dmg --key AuthKey_<key id>.p8 \
  --key-id <key id> --issuer <issuer id> --wait
xcrun stapler staple Atode.dmg
spctl -a -vv Atode.app
```
