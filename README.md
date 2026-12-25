# Atode

Atode (後で, "later") is a read-later app. It replaces Pocket and GoodLinks.
You capture a link, and you read it later on any device.

> **Work in progress.** Atode is an early draft. The rule is "make it work,
> then make it look good". The screens below show the first version of the
> look: one theme for the extension, the web app, the admin site, the
> desktop app, and the mobile app.

## Your data stays yours

Users keep their data, by default and by design. You can run your own
Atode server, or a mirror of one, from the public image and the compose
files. Backups, restore, and the mirror use open formats that you can read
without Atode. See [the self-hosting guide](docs/self-hosting.md),
[data ownership](docs/data-ownership.md), and
[the mirror guide](docs/mirror.md).

## Screenshots

<!-- generated:screenshots:start -->
The screenshots use synthetic accounts, links and tokens.
The first images show the Chrome extension 0.15.0 (with changes after the release).
For the web app 0.7.0 (with changes after the release),
we captured Saved links after sign-in.
The accounts view shows the admin app 0.2.0 (with changes after the release).
Headless Chrome captured these screens with the server 0.16.1.
Widget tests drew the desktop app 0.12.0 (not released yet)
and the mobile app 0.8.0 (not released yet).
Those images omit the window frame and status bar.
[The gallery](docs/screenshots/README.md) includes light and dark screens.

![The popup of the Chrome extension, with saved links](docs/screenshots/extension-popup-links.png)

The popup of the Chrome extension, with saved links. Chrome extension 0.15.0 (with changes after the release).

![The popup of the Chrome extension, in the dark color scheme](docs/screenshots/extension-popup-links-dark.png)

The popup of the Chrome extension, in the dark color scheme. Chrome extension 0.15.0 (with changes after the release).

![The signed-in web app with saved links](docs/screenshots/web-signed-in-light.png)

The signed-in web app with saved links. Web app 0.7.0 (with changes after the release).

![The admin site in the dark color scheme, with synthetic accounts](docs/screenshots/admin-accounts-dark.png)

The admin site in the dark color scheme, with synthetic accounts. Admin app 0.2.0 (with changes after the release).

![The desktop app on macOS, with a search and the details of a link](docs/screenshots/desktop-details-light.png)

The desktop app on macOS, with a search and the details of a link. Desktop app 0.12.0 (not released yet).

![The desktop app in the dark color scheme, with saved links](docs/screenshots/desktop-links-dark.png)

The desktop app in the dark color scheme, with saved links. Desktop app 0.12.0 (not released yet).

![The mobile app for iOS and Android, with saved links](docs/screenshots/mobile-links-light.png)

The mobile app for iOS and Android, with saved links. Mobile app 0.8.0 (not released yet).

![The sync screen of the mobile app, in the dark color scheme](docs/screenshots/mobile-sync-connected-dark.png)

The sync screen of the mobile app, in the dark color scheme. Mobile app 0.8.0 (not released yet).
<!-- generated:screenshots:end -->

## Architecture

<!-- generated:architecture:start -->
[![The Atode architecture map](docs/images/architecture-map.png)](https://www.celesketch.com/p/e76zdv232fptivur7a2d2d6c61a6704e)

Select the image to open the [3D map](https://www.celesketch.com/p/e76zdv232fptivur7a2d2d6c61a6704e) in Celesketch. The viewer shows the
name of a part only when the pointer is on it. So each level below has an
image of the map with every name, and a flowchart.

The level images are captures of the viewer. [`scripts/celesketch-pin-labels.js`](scripts/celesketch-pin-labels.js) moved the
pointer across each level and pinned every label. Celesketch has no label for an
exit to another level. We added those labels; each has the line "Link to the top level".

The flowcharts come from `docs/architecture/celesketch-map.json`, revision 15 of the map,
fetched on 2026-12-09. `mise run readme:overview` writes them again. The
level images are captures from 2026-12-10. They do not change when the map changes.
[docs/architecture.md](docs/architecture.md) has sequence diagrams for a save,
a sync, and a sign-in.

### Overview

```mermaid
flowchart LR
    chrome_extension["Chrome extension"]
    web_app["Web app"]
    exe_proxy["exe.dev proxy"]
    atode_server["Atode server"]
    postgres["Postgres"]
    github_oauth["GitHub OAuth"]
    chrome_extension -->|"link sync"| exe_proxy
    web_app -->|"account calls + cookie"| exe_proxy
    exe_proxy -->|"HTTP :8080"| atode_server
    atode_server -->|"links SQL"| postgres
    atode_server -->|"OAuth code exchange"| github_oauth
    atode_server -->|"accounts SQL"| postgres
    web_app -->|"GitHub sign-in redirect"| exe_proxy
```

- **Chrome extension** (`apps/chrome_extension`): Saves a link on the server, and lists and searches the links of the server. It keeps no link library.
- **Web app** (`apps/web`): Opens Saved links first and separates Sessions from account controls in Settings.
- **exe.dev proxy** (`docs/deployment.md`): The HTTPS proxy of the exe.dev VM. It forwards each request to port 8080 of the server.
- **Atode server** (`packages/atode_server`): A Serverpod server. It serves the API and the web app files on one port.
- **Postgres** (`deploy/compose.yaml`): Holds the links, accounts, clients, token hashes, and web sessions.
- **GitHub OAuth** (`docs/runbooks/github-oauth-app.md`): The GitHub OAuth App that confirms who signs in.

The code has more than the map shows:

- The server has two public names: `atode.nakamadevs.com`, and the old name, which stays for API calls ([#31](https://github.com/NakamaDevs/atode/issues/31)). The DNS is at Cloudflare, as DNS only.
- Passkeys are the default sign-in, on our own server, and GitHub stays as a second option ([#53](https://github.com/NakamaDevs/atode/issues/53), [docs/passkeys.md](docs/passkeys.md)). The extension and the CLI sign in through the browser ([docs/client-sign-in.md](docs/client-sign-in.md)). The map has no passkey part yet.
- Not drawn: the tests, CI, the release scripts, the command-line client in `packages/atode_cli` ([#34](https://github.com/NakamaDevs/atode/issues/34)), the local MCP server in `packages/atode_mcp` ([#29](https://github.com/NakamaDevs/atode/issues/29)), and the planned clients (the remote MCP server [#51](https://github.com/NakamaDevs/atode/issues/51), Alfred workflow [#28](https://github.com/NakamaDevs/atode/issues/28), desktop app [#30](https://github.com/NakamaDevs/atode/issues/30), and mobile app).

### Chrome extension

![The Chrome extension level of the map](docs/images/architecture/level-chrome-extension.jpg)

```mermaid
flowchart LR
    subgraph chrome_extension["Chrome extension"]
        ext_popup["Popup"]
        ext_options["Options page"]
        ext_commands["Worker commands"]
        ext_saver["Link saver"]
        ext_syncer["Link syncer"]
        ext_settings["Settings commands"]
        ext_normalizer["URL normalizer"]
        ext_storage["chrome.storage"]
        ext_backend["Serverpod sync backend"]
    end
    exe_proxy["exe.dev proxy"]
    ext_backend -->|"link sync"| exe_proxy
    ext_popup -->|"save, mark, sync"| ext_commands
    ext_options -->|"server URL, token"| ext_commands
    ext_commands -->|"save tab"| ext_saver
    ext_commands -->|"changes, sync request"| ext_syncer
    ext_commands -->|"settings"| ext_settings
    ext_saver -->|"link created"| ext_syncer
    ext_settings -->|"settings changed"| ext_syncer
    ext_saver -->|"URL"| ext_normalizer
    ext_saver -->|"new link"| ext_storage
    ext_syncer <-->|"links, sync state"| ext_storage
    ext_syncer <-->|"push, pull"| ext_backend
    ext_settings -->|"sync settings"| ext_storage
```

- **Popup** (`apps/chrome_extension/lib/src/popup_view.dart`): The view of the toolbar popup. With `popup_controller.dart`, it saves the tab after a click on "Save this page", lists and searches the links of the server, and shows the saves that wait.
- **Options page** (`apps/chrome_extension/lib/src/options_view.dart`): The options page: the server URL, "Sign in", and the API token.
- **Worker commands** (`apps/chrome_extension/lib/src/worker_commands.dart`): Handles the messages that the popup and the options page send to the service worker.
- **Link saver** (`apps/chrome_extension/lib/src/link_service.dart`): Saves a link on the server at once, or keeps it in the outbox when the server gives no answer. `tab_saver.dart` calls it for a tab or a context-menu click and shows the badge.
- **Link syncer** (`apps/chrome_extension/lib/src/link_service.dart`): Since #77 the extension has no full sync. The link service reads each list and each search from the server, sends each change at once, and sends the outbox when the server answers again.
- **Settings commands** (`apps/chrome_extension/lib/src/settings_commands.dart`): Stores the sync settings and checks the server, for the options page.
- **URL normalizer** (`packages/atode_core/lib/src/normalize_url.dart`): Gives one form to each URL, so the same page is one link.
- **chrome.storage** (`apps/chrome_extension/lib/src/link_service.dart`): `chrome.storage.local`. It holds the settings, the saves that wait (the outbox), and the last 50 links that the popup showed. It holds no link library. `old_library.dart` removes the library of version 0.12.0 and older.
- **Serverpod sync backend** (`apps/chrome_extension/lib/src/server_check.dart`): The calls of the extension on the `link` endpoint of the server, through the generated client: `recent`, `search`, `save`, and `update`.

The code has more than the map shows:

- The extension keeps no link library ([#77](https://github.com/NakamaDevs/atode/issues/77)). The map still draws a link saver and a link syncer; in the code both are the link service in `link_service.dart`.
- After a `429` or with no network, a save waits in the outbox, and an alarm sends it again each minute ([#38](https://github.com/NakamaDevs/atode/issues/38)). The map does not show this.

### Web app

![The Web app level of the map](docs/images/architecture/level-web-app.jpg)

```mermaid
flowchart LR
    subgraph web_app["Web app"]
        web_view["Jaspr app view"]
        web_controller["App controller"]
        web_account_api["Account API"]
        web_client["Serverpod client"]
    end
    exe_proxy["exe.dev proxy"]
    web_client -->|"account calls + cookie"| exe_proxy
    web_view -->|"user actions"| web_controller
    web_controller <-->|"clients, tokens, links"| web_account_api
    web_account_api -->|"account calls"| web_client
    web_view -->|"GitHub sign-in redirect"| exe_proxy
```

- **Jaspr app view** (`apps/web/lib/src/app_view.dart`): The Jaspr view. It holds no logic: every action goes to the controller.
- **App controller** (`apps/web/lib/src/app_controller.dart`): The state and the actions of the web app.
- **Account API** (`apps/web/lib/src/account_api.dart`): The calls of the account endpoint that the web app makes.
- **Serverpod client** (`packages/atode_client/lib/src/protocol/client.dart`): The Serverpod client that `serverpod generate` writes.

### Atode server

![The Atode server level of the map](docs/images/architecture/level-atode-server.jpg)

```mermaid
flowchart LR
    subgraph atode_server["Atode server"]
        request_guard["Request guard"]
        api_token_auth["API token auth"]
        web_files["Web app files"]
        github_sign_in["GitHub sign-in"]
        link_endpoint["Link endpoint"]
        account_endpoint["Account endpoint"]
        link_store["Postgres link store"]
        link_merge["Link state merge"]
        accounts["Accounts + sessions"]
    end
    exe_proxy["exe.dev proxy"]
    postgres["Postgres"]
    github_oauth["GitHub OAuth"]
    exe_proxy -->|"HTTP :8080"| request_guard
    link_store -->|"links SQL"| postgres
    github_sign_in -->|"OAuth code exchange"| github_oauth
    request_guard -->|"API calls"| api_token_auth
    request_guard -->|"static GET"| web_files
    request_guard -->|"/auth/github"| github_sign_in
    api_token_auth -->|"account + client id"| link_endpoint
    request_guard -->|"cookie calls"| account_endpoint
    link_endpoint -->|"save, merge, feed"| link_store
    link_store <-->|"link states"| link_merge
    account_endpoint -->|"clients, tokens"| accounts
    github_sign_in -->|"account + session"| accounts
    api_token_auth -->|"token lookup"| accounts
    account_endpoint -->|"recent links"| link_store
    accounts -->|"accounts SQL"| postgres
```

- **Request guard** (`packages/atode_server/lib/src/guard/request_guard.dart`): Rate limits, the limit of failed authentications, and the bot score. `guard_middleware.dart` runs it before the endpoints.
- **API token auth** (`packages/atode_server/lib/server.dart`): The authentication handler. It finds the account and the client of an API token by the hash of the token.
- **Web app files** (`packages/atode_server/lib/src/web/web_files.dart`): Serves the built web app from memory, with a Content-Security-Policy.
- **GitHub sign-in** (`packages/atode_server/lib/src/auth/github_sign_in.dart`): The `/auth/github` routes: the OAuth redirect, the code exchange, and the session cookie.
- **Link endpoint** (`packages/atode_server/lib/src/links/link_endpoint.dart`): Saves, changes, and deletes links, and gives the change feed of the account of the token.
- **Account endpoint** (`packages/atode_server/lib/src/accounts/account_endpoint.dart`): The calls of the web app, with the session cookie: the account, its clients, its newest links, and its archived links.
- **Postgres link store** (`packages/atode_server/lib/src/links/postgres_link_store.dart`): Reads and writes the link states of one account in Postgres.
- **Link state merge** (`packages/atode_sync/lib/src/link_state.dart`): Merges two states of a link by the time of each field, so every client gets the same result.
- **Accounts + sessions** (`packages/atode_server/lib/src/accounts/accounts.dart`): Accounts, clients, and API tokens. `web_sessions.dart` next to it holds the web sessions.

The code has more than the map shows:

- The link endpoint and the link store refuse a new link when the account is at its link limit ([#40](https://github.com/NakamaDevs/atode/issues/40)). The map does not show this.
<!-- generated:architecture:end -->

## Stack and versions

<!-- generated:stack:start -->
Everything that ships is Dart. `mise run readme:overview` reads each version from the
file in the last column, and `mise run verify` fails when this table is not
current.

| Part | Technology | Version | Source |
|---|---|---|---|
| All code | Dart SDK | 3.14.1 | `mise.toml` |
| Chrome extension | Chrome Manifest | V3, Chrome 120 or later | `apps/chrome_extension/web/manifest.json` |
| Chrome extension and web app | [Jaspr](https://pub.dev/packages/jaspr), compiled with dart2js | 0.23.5 | `pubspec.lock` |
| Server | [Serverpod](https://pub.dev/packages/serverpod) | 4.2.0 | `pubspec.lock` |
| Clients | [serverpod_client](https://pub.dev/packages/serverpod_client) | 4.2.0 | `pubspec.lock` |
| Database, deployed | Postgres image | `cgr.dev/chainguard/postgres@sha256:fb82fd849d46` | `deploy/compose.yaml` |
| Database, local and tests | Postgres image | `postgres:17.12-alpine@sha256:f9cf3e1f0066` | `scripts/server-db-up.sh` |
| Server image | Base image | `cgr.dev/chainguard/glibc-dynamic@sha256:92f18a7d6956` | `deploy/Dockerfile` |
| E2E checks | [puppeteer](https://pub.dev/packages/puppeteer) with the local Google Chrome | 3.29.0 | `pubspec.lock` |
| Local development stack | Aspire CLI | 17.0.0 | `mise.toml` |
| Local development stack | Node.js, for the TypeScript AppHost of Aspire | 24.23.0 | `mise.toml` |
| Local debugging | Sentry CLI, for `sentry local` | 4.0.0 | `mise.toml` |

An image that is pinned by digest shows the first 12 characters of the digest.
The deployed Postgres image has no version tag in the repository. The
extension calls `chrome.*` through its own `dart:js_interop` bindings, not
through the `chrome_extension` package. Flutter is not in the repository:
the Flutter apps are planned.
Node is a tool of the local development stack only ([#35](https://github.com/NakamaDevs/atode/issues/35)). No part that ships uses it.
<!-- generated:stack:end -->

## Plan

- Capture: a Chrome extension first, then the share sheet on iOS and Android.
- List: a Flutter app for mobile and desktop, and a Jaspr web app.
- Import: a GoodLinks importer that sends batches and can resume.
- Storage: local-first on each client, with sync through CloudKit or a
  multi-tenant Serverpod backend.

Everything is Dart. Shared code lives in pure-Dart packages under `packages/`.
The apps under `apps/` use them.

## Contributing

Atode is open source under the MIT license. Work is tracked in
[GitHub issues](https://github.com/NakamaDevs/atode/issues).
The [project board](https://github.com/orgs/NakamaDevs/projects/5) shows
the status of each issue. [docs/project-board.md](docs/project-board.md) says
how it is set up and how to keep it current.

Run `mise run git-hooks:install` once, then `mise run verify` before you push.

Use the [design guide](design/README.md) to edit navigation in Elyx.
The web and Flutter themes share the same [design tokens](design/tokens/navigation.elyx).
Only the design tools need pnpm. The apps use the generated CSS and Dart files.

Write each acceptance criterion as a Gherkin scenario in [docs/specs](docs/specs/).
See the [format and examples](docs/plans/2026-12-07-chrome-extension.md#spec-first).
Run `mise run lint:gherkin` to check the specs or `mise run gherkin:export`
to write `.feature` files to `build/gherkin/`.

`mise run dev` starts Postgres, the server, and the web app on your machine,
with one dashboard for their logs. [docs/development.md](docs/development.md)
says how to use it.

`mise run screenshots` makes the screenshots again, and
`mise run readme:overview` writes the generated parts of this page: the
screenshots, the architecture, and the stack.
