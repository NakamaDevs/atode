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
| Privacy policy | https://atode.nakamadevs.com/privacy (live, checked on 2026-12-28) |

The short description is the `description` of
`apps/chrome_extension/web/manifest.json`. A test keeps them equal.

## Detailed description

Atode saves the page you are on to a reading list. Click the Atode button
and choose "Save this page", or right-click a page or a link and choose
"Save to Atode". You can also save all tabs of a window as a session.

- A save happens only when you ask. Atode keeps the address, the title,
  and the save time of each page that you save. It does not read the page
  content or your history.
- "Save all tabs" saves each web tab of the window, pinned tabs too, as
  one session. You can type a name for it. Then Atode shows the session
  in the Atode web app and closes the saved tabs. Pinned tabs stay open,
  and so does each tab that was not saved. If the web app does not open,
  no tab closes. Options change what closes, and can make a click on the
  button save all tabs. "Sessions" in the popup lists your sessions and
  opens one again in a new window. Sessions need a sign-in and a
  connection. "Open Atode" shows your links in the Atode web app.
- Keyboard shortcuts save this tab or all tabs. You can change them in
  Chrome.
- Atode does not save the same page twice. It ignores tracking parameters
  in the address when it compares pages.
- Sign in to your Atode account to see your links. The popup lists them
  from the server, 50 at a time, with a "More" button. The search field
  searches the titles and addresses on the server. You can open a link,
  mark it read or unread, and archive it. These changes need a
  connection.
- When you save one page or link with no connection, or before you sign
  in, the save waits in the browser. The popup shows it as "Waits for the
  server". Atode sends it after you sign in, or when the connection
  comes back.
- To sign in, choose "Set up sync" in the popup, then "Sign in" on the
  options page. Your links are then also in the Atode web app and on
  your other devices.
- An Atode account needs an invite from the owner of the server. You sign
  in with a passkey or with GitHub. "Delete account" on the options page
  opens the page of the server that deletes the account and its data.
- You can use the default server, https://atode.nakamadevs.com/, or set
  the address of an Atode server that you run yourself. That server needs
  https, unless it runs on the same computer.

Atode is open source: https://github.com/NakamaDevs/atode

## Images

The files are in `apps/chrome_extension/store/images/`. Upload the
screenshots in this order. `mise run extension:store-images` makes them
again from the Store ZIP, with synthetic data (GH84-AC6). Look at each image
before an upload. The popup shows 1.3 times larger than in Chrome.

| # | File | Headline | Size | Source of the claim |
|---|---|---|---|---|
| 1 | `screenshot-1-save-this-page.png` | Save the page you are on and read it later | 1280x800 | The manifest description |
| 2 | `screenshot-2-save-all-tabs.png` | Save all tabs of a window as one session | 1280x800 | `lib/src/session_service.dart` |
| 3 | `screenshot-3-sessions.png` | Open a session again in a new window | 1280x800 | `lib/src/session_service.dart` (`open`) |
| 4 | `screenshot-4-data.png` | See what Atode sends before you sign in | 1280x800 | `lib/src/options_view.dart` (GH132-AC1, from 0.17.0 on) |
| 5 | `screenshot-5-dark.png` | Light or dark, like your system | 1280x800 | `packages/atode_web_theme/atode.css` (`prefers-color-scheme`) |
| Small promo tile | `promo-small-440x280.png` | Read it later | 440x280 | The manifest description |
| Marquee promo tile | `promo-marquee-1400x560.png` | Save the page you are on and read it later | 1400x560 | The manifest description |

Image 4 shows a text that 0.16.0 does not have. Upload it with 0.17.0. In
image 2 the option "Keep the tabs open" is on, so the popup shows the result.

## Source of each claim

| Claim | Source |
|---|---|
| "Save this page" and menu item save | `apps/chrome_extension/lib/src/save_page_button.dart`, `apps/chrome_extension/web/background.dart`, `lib/src/chrome_api.dart` (`contexts: page, link`) |
| Address, title, and save time only | `lib/src/tab_saver.dart`, `packages/atode_client/lib/src/link_mapping.dart`; no `scripting` permission, no content script |
| All tabs of a window, close, sessions | `lib/src/session_service.dart`, `lib/src/sessions_view.dart`, `lib/src/tab_options.dart` |
| No tab closes when the web app does not open | `lib/src/session_service.dart` (`webAppLoaded`), GH109-AC25 |
| Keyboard shortcuts | `commands` in `web/manifest.json` |
| The page that deletes the account | `lib/src/options_view.dart` ("Delete account"), `docs/specs/gh-105-account-deletion.md` |
| No duplicate save, tracking parameters ignored | `packages/atode_core/lib/src/normalize_url.dart` |
| Popup lists from the server, 50 at a time, "More", search | `lib/src/popup_view.dart`, `lib/src/popup_controller.dart`, `lib/src/link_service.dart` (`pageSize`) |
| Open, read, unread, archive; changes need a connection | `lib/src/popup_view.dart` |
| A save waits with no connection or before sign-in | `lib/src/link_service.dart` (`Outbox`), `lib/src/popup_view.dart` ("Waits for the server") |
| Sign-in path | `lib/src/popup_view.dart` ("Set up sync"), `lib/src/options_view.dart` ("Sign in"), `lib/src/sign_in_commands.dart` |
| Invite, passkey, GitHub | `docs/passkeys.md`, `docs/client-sign-in.md` |
| Server of your choice, with https | `lib/src/options_controller.dart` (`defaultServerUrl`), `lib/src/server_url.dart` (`parseNewServerUrl`), GH132-AC2 |

## Open items

- The owner confirms the category.
- **The live listing of 0.16.0 has the text of 0.14.0** (read on 2026-12-28,
  #132). It says "Click the Atode button" to save. Since 0.15.0 a click
  opens the popup and saves nothing. The owner pastes the "Detailed
  description" of this file into the dashboard. The live text also has no
  sentence about "Delete account". On 2026-12-24 its one image showed the
  popup of an older version, with no "Save this page". The image was not
  looked at again.
- The sentence about https (#132) is true only from 0.17.0 on.
  Paste the text when that version is live, or leave that sentence out.
- The "Sign in" of the Store build does not work with the files in
  `deploy/selfhost/`: they allow only the ID of the GitHub build. A token
  works.
- The owner looks at the new images and uploads them (GH84-AC6).
- The claims about sessions, shortcuts (#109), and the account deletion
  (#105) are new in 0.14.0. Check them against the released 0.14.0 Store
  ZIP. "Delete account" needs a server with the page `/delete-account`.
- "Save this page" (#101) is new in 0.15.0. Check it against the released
  0.15.0 Store ZIP. The Store texts of 0.14.0 say that a click on the
  button saves the page.
- Each other claim was checked against the released 0.13.0 Store ZIP
  (`chrome-extension-v0.13.0`, SHA-256
  `2e27744ca6d62ff80e301b6b7ed32dd01b11c8469c98238aca02ba94869a4358`) and
  its source.
