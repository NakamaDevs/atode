# Chrome Web Store listing draft

Draft for GH-84 (GH84-AC5). Spec: `docs/specs/gh-84-chrome-web-store.md`.
The owner pastes these fields into the Store dashboard. Nothing here is
submitted.

## Fields

| Field | Value |
|---|---|
| Name | Atode |
| Short description | Save the page you are on and read it later. |
| Category | Productivity: Workflow & Planning (owner choice; the other fit is Productivity: Tools) |
| Language | English |
| Website | https://atode.nakamadevs.com/ |
| Support | https://github.com/NakamaDevs/atode/issues |
| Privacy policy | https://atode.nakamadevs.com/privacy (GH84-AC8; not live yet) |

The short description is the `description` of
`apps/chrome_extension/web/manifest.json`. A test keeps them equal.

## Detailed description

Atode saves the page you are on to a reading list. Click the Atode button,
or right-click a page or a link and choose "Save to Atode".

- A save happens only when you ask. Atode keeps the address, the title,
  and the save time of that page. It does not read the page content or
  your history.
- Atode does not save the same page twice. It ignores tracking parameters
  in the address when it compares pages.
- The popup shows your saved links. You can open a link, mark it read or
  unread, and archive it.
- Atode works with no account. Your links stay in this browser.
- Sync is optional. In the popup, choose "Set up sync". On the options
  page, choose "Sign in". Then Atode syncs your links with your Atode account, and you can
  read them in the Atode web app and on your other devices.
- An Atode account needs an invite from the owner of the server. You sign
  in with a passkey or with GitHub.
- You can use the default server, https://atode.nakamadevs.com/, or set
  the address of an Atode server that you run yourself.

Atode is open source: https://github.com/NakamaDevs/atode

## Source of each claim

| Claim | Source |
|---|---|
| Toolbar button and menu item save | `apps/chrome_extension/web/background.dart`, `lib/src/chrome_api.dart` (`contexts: page, link`) |
| Address, title, and save time only | `lib/src/tab_saver.dart`, `packages/atode_client/lib/src/link_mapping.dart`; no `scripting` permission, no content script |
| No duplicate save, tracking parameters ignored | `packages/atode_core/lib/src/normalize_url.dart` |
| Popup: open, read, unread, archive | `lib/src/popup_view.dart` |
| No account needed | `lib/src/tab_saver.dart` writes to `chrome.storage.local`; sync starts only with settings |
| Optional sign-in and sync | `lib/src/popup_view.dart` ("Set up sync"), `lib/src/options_view.dart` ("Sign in"), `lib/src/sign_in_commands.dart`, `packages/atode_local/lib/src/link_syncer.dart` |
| Invite, passkey, GitHub | `docs/passkeys.md`, `docs/client-sign-in.md` |
| Server of your choice | `lib/src/options_controller.dart` (`defaultServerUrl`) |

## Open items

- The owner confirms the category.
- The privacy policy URL works only after GH84-AC8 is deployed.
- Store images come from GH84-AC6.
