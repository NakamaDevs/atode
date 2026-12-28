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

Paste the text in the block with no change. Each paragraph is one line.

```text
Save the page you are on and read it later. Atode keeps your reading list in one place: in Chrome, in the Atode web app, and on your other devices.

SAVE A PAGE
• Click the Atode button and choose "Save this page".
• Or right-click a page or a link and choose "Save to Atode".
• Or use a keyboard shortcut. You can change the shortcuts in Chrome.
• Atode does not save the same page twice. It ignores tracking parameters when it compares addresses.
• With no connection, or before you sign in, the save of a page or link waits in the browser. Atode sends it later.

SAVE ALL YOUR TABS
• "Save all tabs" saves each web tab of the window as one session. You can give it a name.
• Atode shows the session in the web app, and then closes the saved tabs. Pinned tabs stay open. If the web app does not open, no tab closes.
• Choose "Sessions" to open all the tabs again in a new window.
• In "Settings", you can choose to keep the tabs open.
• Sessions, your list, and the search need a sign-in and a connection.

FIND IT AGAIN
• See your saved links in the popup, and search their titles and addresses.
• Open a link, mark it read or unread, or archive it.
• Choose "Open Atode" to open the web app.

YOUR DATA
• Atode saves a page only when you ask. It keeps the address, the title, and the time. It does not read the content of the page or your browsing history.
• Your links go only to the server that you choose. Before you sign in, the settings page lists what Atode sends.
• You can delete your account and its data. After you sign in, "Delete account" on the settings page opens the page for this.
• Privacy policy: https://atode.nakamadevs.com/privacy

CREATE AN ACCOUNT
Right now, the default server at https://atode.nakamadevs.com/ is invite-only. You need an invite to make an account. Then choose "Set up sync" in the popup and "Sign in", with a passkey or with GitHub.

With no invite, you can run your own server.

RUN YOUR OWN SERVER
Atode is open source. You can keep your links on a server that you run yourself with Docker.
1. Follow the guide: https://github.com/NakamaDevs/atode/blob/main/docs/self-hosting.md
2. In the popup, choose "Settings" and enter the address of your server. It needs https, unless it runs on the same computer.
3. Choose "Sign in" with a passkey, or paste an API token of your server.

SOURCE CODE AND HELP
https://github.com/NakamaDevs/atode
```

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
| "Save this page" and "Save to Atode" | `lib/src/save_page_button.dart`, `web/background.dart`, `lib/src/chrome_api.dart` (`contexts: page, link`) |
| Keyboard shortcuts | `commands` in `web/manifest.json` |
| No duplicate save, tracking parameters ignored | `packages/atode_core/lib/src/normalize_url.dart` |
| A save waits with no connection or before sign-in | `lib/src/link_service.dart` (`Outbox`), `lib/src/links_view.dart` ("Waits for the server") |
| All tabs of a window as one session, with a name; the web app opens, then the saved tabs close; pinned tabs stay | `lib/src/session_service.dart` (`save`), `lib/src/tab_options.dart` |
| No tab closes when the web app does not open | `lib/src/session_service.dart` (`webAppLoaded`), GH109-AC25 |
| "Sessions" opens the tabs in a new window | `lib/src/sessions_view.dart`, `lib/src/session_service.dart` (`open`) |
| "Settings" can keep the tabs open | `lib/src/tab_options_view.dart` ("Keep the tabs open after "Save all tabs"") |
| Sessions, the list, and the search need a sign-in and a connection | `lib/src/session_service.dart`, `lib/src/link_service.dart` |
| Links in the popup, search in titles and addresses | `lib/src/popup_view.dart`, `lib/src/link_service.dart` |
| Open, read, unread, archive | `lib/src/links_view.dart` |
| "Open Atode" opens the web app, at its Sessions page | `lib/src/popup_header.dart`, `lib/src/session_service.dart` (`openWeb`) |
| Address, title, and time only; no content, no history | `lib/src/tab_saver.dart`, `packages/atode_client/lib/src/link_mapping.dart`; no `scripting` or `history` permission, no content script |
| The links go to the server that the person chooses | `lib/src/options_controller.dart` (`defaultServerUrl`), `lib/src/link_service.dart` |
| The settings page lists what Atode sends | `lib/src/options_view.dart` (`_Disclosure`), GH132-AC1 |
| "Delete account" after a sign-in | `lib/src/options_controller.dart` (`accountDeletionUrl`), `docs/specs/gh-105-account-deletion.md` |
| Invite, "Set up sync", "Sign in", passkey, GitHub | `lib/src/links_view.dart`, `lib/src/options_view.dart`, `docs/passkeys.md`, `docs/client-sign-in.md` |
| Your own server with Docker; "Sign in" with a passkey, or a token | `docs/self-hosting.md`, `deploy/selfhost/compose.yaml` (#168) |
| The address needs https, except on the same computer | `lib/src/server_url.dart` (`parseNewServerUrl`), GH132-AC2 |

Paths that start with `lib/` or `web/` are in `apps/chrome_extension/`.

## Open items

- The owner confirms the category.
- **The live listing of 0.16.0 has the text of 0.14.0** (read on 2026-12-28,
  #132). It says "Click the Atode button" to save. Since 0.15.0 a click
  opens the popup and saves nothing. The owner pastes the "Detailed
  description" of this file into the dashboard. The live text also has no
  sentence about "Delete account". On 2026-12-24 its one image showed the
  popup of an older version, with no "Save this page". The image was not
  looked at again.
- The sentence about https, and the one about the list on the settings page,
  are true only from 0.17.0 on (#132). Paste the text when that version is
  live, or leave the two sentences out. A saved draft is not public.
- "Sign in" of the Store build on a self-hosted server needs the
  `deploy/selfhost/compose.yaml` of #168 on `main`. The owner of an existing
  server downloads it and starts again. A token works with each version.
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
