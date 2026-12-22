# Chrome Web Store privacy practices draft

Draft for GH-84 (GH84-AC7). The owner types these answers into the Privacy
tab of the Store dashboard. The reasons for each permission and each URL
are in `apps/chrome_extension/store/permissions.json`, and the store check
keeps that file equal to the manifest.

## Single purpose

Save the page you are on, or all tabs of the window, to your Atode
reading list, and optionally sync that list with your Atode account.

## Permission reasons

Copy each reason from `apps/chrome_extension/store/permissions.json`:
`alarms`, `contextMenus`, `identity`, `storage`, and `tabs`. The manifest
asks for no host permission.

`tabs` replaces `activeTab` since 0.14.0 (#109). "Save all tabs" needs the
address and the title of each tab of the window, and `activeTab` gives
only one tab. Chrome shows "Read your browsing history" for `tabs`. Atode
does not read the history.

## Remote code

Answer: **No, I am not using remote code.**

Reason: all JavaScript is in the package. It is compiled from Dart with
`dart compile js`. The pages load only scripts from the package, and the
manifest has no remote script source. The extension sends and receives
only JSON data. `scripts/extension_store.py verify` fails on `eval`,
`new Function`, `importScripts`, a remote script tag, and a content
security policy that allows remote or eval code.

## Data that leaves the browser

Data leaves the browser only after the person chooses "Sign in" on the
options page (the popup links there with "Set up sync").
It goes only to the server on the options page. The default is
`https://atode.nakamadevs.com/`. With no sign-in, Atode sends nothing.

| Data | When | Source |
|---|---|---|
| Address, title, and save time of each saved link | each save, after sign-in | `packages/atode_client/lib/src/link_mapping.dart` |
| Address, title, save time, and session tag of each web tab of the window | each "Save all tabs", after sign-in | `lib/src/session_service.dart` (`save`) |
| The session tag of a session to open | each "Open" of a session, after sign-in | `lib/src/session_service.dart` (`open`) |
| Read, archive, favorite, tags, and the time of each change | each change in the popup, after sign-in | `packages/atode_client/lib/src/link_mapping.dart` |
| The words that the person types in the search field of the popup | each search, after sign-in | `lib/src/server_check.dart` (`link.search`) |
| A device label, such as "Chrome on macOS", and a random installation ID | sign-in | `lib/src/options_controller.dart` (`browserLabel`), `lib/src/sign_in_commands.dart` (`installationKey`) |
| Sign-in request: PKCE challenge, state, and the redirect `https://<extension id>.chromiumapp.org/oauth` | sign-in | `packages/atode_client/lib/src/browser_handoff.dart` |
| Access and refresh tokens of the device | each server call, and sign-out | `packages/atode_local/lib/src/settings_credential_store.dart` |

Atode reads from the browser only the address and title of the tab that
the person saves, or the address of the link that the person
right-clicks. When the popup opens, it asks Chrome if there is an active
tab to save, and sends nothing of it (#101). When the person saves all tabs, with the popup, the
button, its menu, or a shortcut, Atode reads the address and title of
each tab of that window. It sends only the `http` and `https` tabs. Before
it closes them, it reads the address, title, and load state of the tab
that shows the session, and sends nothing of it. When the person chooses "Open
Atode" or "Open session", Atode asks Chrome for the open tabs of the Atode
server, to show that tab, and sends nothing of it. It reads no tabs at
other times.
It does not read page content or history.

## Data kept in the browser

All in `chrome.storage`, on this device only:

| Data | When | Removed | Source |
|---|---|---|---|
| The saves that wait for the server: address, title, and save time | a save with no connection, or before the sign-in | when the server has them | `lib/src/link_service.dart` (`Outbox`, `atode.outbox.v1`) |
| A copy of the last first page of the popup, at most 50 links | after the sign-in, each time the popup reads that page from the server | at sign-out | `lib/src/link_service.dart` (`RecentCache`, `atode.recent.v1`) |
| The server URL, the account name, and the device label | at sign-in | at sign-out | `lib/src/sign_in_commands.dart` (`accountKey`) |
| A random installation ID | at the first sign-in | with the extension | `lib/src/sign_in_commands.dart` (`installationKey`) |
| The options for tabs: what a click does, and which tabs close | when the person changes one | with the extension | `lib/src/tab_options.dart` (`atode.tabs.v1`) |
| The refresh token (`chrome.storage.local`) and the access token (`chrome.storage.session`) | at sign-in | at sign-out | `packages/atode_local/lib/src/settings_credential_store.dart` |

The list of links and the search are on the server. The browser keeps
no other links. GH84-AC11 proves that a sign-out removes the tokens and
keeps the saves that wait.

## Data-use boxes

| Store box | Answer | Why |
|---|---|---|
| Personally identifiable information | Yes | The Atode account has a name and an email. The extension shows the account name after sign-in. |
| Health information | No | |
| Financial and payment information | No | |
| Authentication information | Yes | The device tokens, after sign-in. |
| Personal communications | No | |
| Location | No | |
| Web history | Yes | Only the pages that the person saves, one at a time or all tabs of a window. Not the browsing history. |
| User activity | No | Atode records no clicks, keys, or scrolls. |
| Website content | No | Atode keeps the title only. No page text. |

The owner checks the boxes that the final policy text supports. If the
reviewer reads "Web history" as the full history, the answer stays "Yes"
with the reason above.

## Certifications

Check all three:

1. I do not sell or transfer user data to third parties, apart from the
   approved use cases.
2. I do not use or transfer user data for purposes that are unrelated to
   my item's single purpose.
3. I do not use or transfer user data to determine creditworthiness or
   for lending purposes.

## Limited Use

Atode calls no Google API that gives user data.
`chrome.identity.launchWebAuthFlow` opens the sign-in page of the Atode
server. It does not use a Google account. The privacy policy still holds
the Limited Use statement word for word (GH84-AC8):

> The use of information received from Google APIs will adhere to the
> Chrome Web Store User Data Policy, including the Limited Use
> requirements.

## Open items

- The privacy policy page is not live (GH84-AC8). Its draft must name
  "Save all tabs" before the submission (#109).
- A test must compare these data items with the privacy policy (GH84-AC8).
