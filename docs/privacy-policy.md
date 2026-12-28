# Atode privacy policy

Effective date: December 28, 2026.

This policy tells you what data Atode keeps about you, why, where, and for
how long. It covers the Atode server at `https://atode.nakamadevs.com`,
the web app on that server, the Chrome extension, the iOS, Android, and
macOS apps, the command-line tool (CLI), the MCP tools, and the Alfred workflow.

## Who runs Atode

NakamaDevs runs the server at `https://atode.nakamadevs.com`. Contact:
`nakamadevs.25@gmail.com`.

Atode is open source. Anybody can run an Atode server. When you use a
server that somebody else runs, that person is the operator of that
server. This policy does not cover their server. Ask that operator.

## What Atode does not do

- Atode does not sell your data.
- Atode does not show ads.
- Atode has no analytics, no tracking, and no third-party scripts.
- Atode does not read your browsing history.
- The Chrome extension and the apps do not read the content of a page.
  Of the Atode apps, only two send the text of a page to the server: the
  GoodLinks import of the CLI, and a restore from a backup folder with
  the CLI or the macOS app. See [Data on the server](#data-on-the-server).
- The Chrome extension reads your open tabs only when you use it: to open
  the popup, to save one tab, to save all tabs of a window, or to open
  Atode or a session. See
  [Data of the Chrome extension](#data-of-the-chrome-extension).
- Atode uses your data only to run the service: to give you your reading
  list, to sign you in, and to protect your account and the server, for
  example with rate limits and the bot check.

## Data on the server

The server keeps this data in a PostgreSQL database. It keeps the data
only to give you your reading list on each of your devices, to sign you
in, and to protect your account and the server.

| Data | Why | How long |
|---|---|---|
| Your account: a random ID, the creation time, and a link limit | To keep your data apart from the data of other people | Until the account is deleted |
| The numeric GitHub user ID and the GitHub login, if you sign in with GitHub | To know you at the next GitHub sign-in | Until the account is deleted |
| A display name and a random user handle, if you make a passkey account | To show your account and to find your passkeys | Until the account is deleted |
| The public key, the name, and the use counter of each passkey | To check a passkey sign-in | Until you remove the passkey |
| A hash of the recovery code | To check a recovery code | Until you make a new code |
| A recovery email address and the time of its check, if you set one | Only to send the address check and the recovery link | Until you remove it |
| The links that you save: address, title, tags (a session of saved tabs is a tag), favorite, read and archive state, save time, source, and the device that saved it | Your reading list | Until the account is deleted. See [Delete your data](#delete-your-data) |
| Your notes and highlights, and the data that an import adds to a link | Your reading list | As the links |
| The text of a saved page, in Markdown, when the CLI imports it from GoodLinks, or a restore sends it from a backup folder | To show and search the page | Until you delete the link |
| Each device that you sign in: the name, the kind, a random installation ID, the sign-in method, and the times of sign-in and last use | To show your devices and to sign them out | Until you sign the device out, then 30 days |
| Hashes of the device tokens and of the web session | To check each call | Until sign-out, or 30 days with no use |
| The backup report of a device: the device name, the time, the result, the number of links, the folder name, and a hash of the backup | To show the state of your backups | Until the account is deleted |
| An export file of your account, when you ask for one: a zip with your account data, your links, and the text of your pages | To give you a copy of your data | 24 hours, or until the server restarts, or until the account is deleted |

A device that saved a link stays in the list as signed out after the 30
days, as long as one of its links exists, because each link names the
device that saved it. It has no token and no session.

The device name is the name that the app sends. The CLI uses the host
name of your computer, which can hold your name.

The server also keeps short-term data for a sign-in: a hash of each
sign-in challenge (one hour), the sign-in requests of apps (one day), and
the invite codes (one day after use). The names and return addresses of
MCP clients stay while a device uses them.

### Network addresses

- The rate limits keep the IP address of each request in memory for some
  minutes. The limit of recovery requests keeps it in memory for one
  hour.
- A sign-in request of an app, and each MCP client that registers, keep a
  SHA-256 hash of the IP address. The sign-in request goes after one day.
  The MCP client stays while a device uses it.
- When a rate limit stops a request, or the bot check flags it, the
  server writes the IP address to its log. The log keeps at most 3 files
  of 10 MB, then removes the oldest lines.

### Cookies

The web app uses only the cookies that sign-in needs:

- `atode_session` keeps you signed in.
- `atode_oauth` and `atode_authz` hold a sign-in that has not finished.
  They go after the sign-in.

The web app keeps no data in the local storage of the browser.

## Data of the Chrome extension

The extension sends data only after you connect it to a server on its
options page: with "Sign in", or with an API token that you paste under
"Use an API token instead". After the sign-in, or when you save a token,
the extension calls the server to check it, and sends the saves that
wait. The extension sends data only to the server on the options page.
With no sign-in and no token, it sends nothing to a server. Each call
gives the server the IP address of your computer. See [Network
addresses](#network-addresses).

| Item | Data | Where |
|---|---|---|
| `saved-link` | The address, title, and save time of each link that you save | Sent to the server |
| `saved-session` | When you choose "Save all tabs": the address, title, and save time of each `http` and `https` tab of that window, pinned tabs too, with one session tag. The tag is the name that you type, or the local date and time | Sent to the server. The extension keeps no copy of the session |
| `session-open` | The session tag of a session that you open | Sent to the server |
| `link-state` | Read, archive, favorite, tags, and the time of each change | Sent to the server |
| `search-words` | The words that you type in the search field of the popup | Sent to the server |
| `device-label` | A device label, such as "Chrome on macOS", and a random installation ID | Sent to the server at sign-in |
| `sign-in-request` | The sign-in request: a PKCE challenge, a state value, and the return address of the extension | Sent to the server at sign-in |
| `extension-version` | The version of the extension, such as `chrome-extension/0.16.0`. The server can refuse a version that is too old | Sent to the server each time the extension reads your links |
| `device-tokens` | The access and refresh tokens of the device | Sent to the server with each call |
| `outbox` | The saves that wait for the server: address, title, and save time | In the browser, until the server has them |
| `recent-cache` | A copy of the first page of the popup, at most 50 links | In the browser, until sign-out |
| `pending-sign-in` | A sign-in that is not finished: its request, its one-time secret, and the device label | In the browser, until the sign-in ends or Chrome closes |
| `account-settings` | The server address, the account name, and the device label | In the browser, until sign-out |
| `installation-id` | A random installation ID | In the browser, until you remove the extension |
| `stored-tokens` | The refresh token and the access token | In the browser, until sign-out |
| `tab-options` | Your choices for "Save all tabs": what a click on the button does, and which tabs close | In the browser, until you remove the extension |

The extension asks Chrome for the `tabs` permission. Chrome shows it as
"Read your browsing history". The extension reads tabs only at these
times, and it reads no page content:

- When you open the popup, it asks Chrome for the active tab, to know if
  there is a page to save. It keeps and sends nothing of that tab.
- When you save one tab, it reads the address and the title of that tab.
  When you right-click a link, it reads the address of that link.
- When you choose "Save all tabs", with the popup, the button, its menu,
  or a keyboard shortcut, it reads the address and the title of each tab
  of that window. It sends only the `http` and `https` tabs.
- After that save, it opens the session in the Atode web app. Before it
  closes the saved tabs, it reads the address, the title, and the load
  state of the tab that shows the session, so that no tab closes when the
  web app did not open. It sends nothing of that tab. Then it reads the
  tabs of that window again, so that it closes only a tab that still
  shows the saved address.
- When you choose "Open Atode" or "Open session", it looks for an open
  tab of your Atode server, to show that tab. It sends nothing of it.

"Save all tabs" goes straight to the server, with no queue in the
browser. Before you connect it to a server, it saves nothing, keeps
nothing, and closes no tab.

### Google APIs

Atode uses no Google API that gives user data. The extension uses
`chrome.identity.launchWebAuthFlow` only to open the sign-in page of your
Atode server. It does not use your Google account.

> The use of information received from Google APIs will adhere to the
> Chrome Web Store User Data Policy, including the Limited Use
> requirements.

## Data of the apps, the CLI, the MCP tools, and Alfred

The iOS app, the Android app, the macOS app, and the CLI keep a copy of
your links on your device. They keep the device token in the Keychain of
the system, or in the Secret Service on Linux. The Android app keeps it in
an encrypted store that a key of the Android Keystore protects. The MCP tools and the Alfred workflow use
the CLI and its copy. These apps send your links only to the server that
you sign in to. They have no analytics and no crash reports. The apps
use the Inter font from their own files and download no fonts.

If the backup of your phone or tablet is on, Android or iOS can put the
copy of your links in that backup. The system can also copy the links to a
new device when you move your data. The device token does not go to the new
device, so you sign in again there.

When you share to Atode on Android, the app keeps the full shared text and
its subject in its private folder until it has processed the share. If the
save fails, they stay there until a later save works, or until you clear
the data of the app or remove it. A file that the app cannot read also
stays there. Android backup and device transfer leave out this folder.

## Service providers

Atode shares your data only with these service providers, to run the
service.

The server does not request the pages of your links. When you open a
link, your browser goes to that site. The server requests one other
kind of address: when an MCP client signs in, the server gets the
metadata document of that client from the address that the client
gives. That request holds no data about you.

| Provider | What it does | What it gets |
|---|---|---|
| exe.dev | Hosts the virtual machine of the server, its database, its logs, and its backups. Its HTTPS proxy carries each request to the server | All server data, and the IP address of each request |
| GitHub | Signs you in, if you choose GitHub | Your GitHub sign-in. Atode asks GitHub only for your numeric user ID and your login, with no extra access |
| Cloudflare | Delivers the recovery email, if you set an address. Cloudflare also answers the DNS name of the server, with no proxy | Your email address and the text of each message |

The recovery messages have no tracking and no remote content. The server
does not write an email address, a code, or a recovery link to its log.

## Backups

Each night the server writes a copy of its database to the disk of the
same virtual machine. It keeps the 7 newest nightly copies, of the last 7
days. Before each update of the server it writes one more copy. After a
good nightly copy, the nightly run deletes each update copy that is 28
days old or older. A night with a failed copy deletes nothing. So data
that you delete normally stays in a backup copy for about 28 to 30 days
after the deletion, and longer if nightly copies fail. The operator can
also copy a backup to another folder. Such a copy is outside this rule
and this policy sets no time limit for it.

## Mirrors

If NakamaDevs runs a mirror of this server, the mirror is a second server
that keeps a full copy of the database, over an encrypted Tailscale
connection. It holds the same data as the main server, and a deletion
reaches it in about a second.

## Get your data

- The CLI and the macOS app write a backup of your links as JSON and
  Markdown files in a folder that you choose (`atode backup`). They can
  read it again (`atode restore`).
- On the page `https://atode.nakamadevs.com/delete-account`, ask the
  server for an export of all your data. The server makes one zip file,
  with your account data, your links, and the text of your pages. It
  keeps the file for 24 hours, or until it restarts. Each column in the
  account data is named in the source, so no secret goes into an export
  by accident.

## Delete your data

- Delete a link in any app. The server removes the text of the page at
  once. It keeps a deleted record of the link, with its address, title,
  tags, notes, and highlights, so your other devices also delete it.
  That record stays until the account is deleted.
- Remove your recovery email or a passkey on the account page of the web
  app.
- Sign out a device on the account page. Its tokens stop at once.
- To delete your account and all its data, choose "Delete my account" on
  the page `https://atode.nakamadevs.com/delete-account`. The server
  can ask you to sign in again first. It deletes the account, its
  links and their deleted records, the text of the pages, the devices
  and their tokens, the passkeys, the recovery code, the recovery email,
  and the backup reports, in one step. It keeps no disabled account. An
  invite that you made stays, with no maker, because it belongs to the
  server.

A deletion reaches the backups only when the old copies go. See
[Backups](#backups).

## Children

Atode does not ask for your age.

## Changes to this policy

The text of this policy is in the Atode repository, in
`docs/privacy-policy.md`, with the history of each change. The server
shows the text of its deployed version at `/privacy`.
