# GH-147. Offline demo of the web app

[Issue #147](https://github.com/NakamaDevs/atode/issues/147) · Uses the navigation of [GH-133](gh-133-global-navigation.md)

A visitor of `nakamadevs.com/projects/atode/demo/` tries Atode with sample links.
The demo has no server, no account and no network call.
The Genkan site (Linear NAK-1479) embeds the bundle from a pinned release ZIP.

## Decisions

1. **The seam is `AccountApi`.** The views talk to `AppController`, and the controller talks to `AccountApi`.
   The real app keeps `ServerAccountApi`. The demo gives `DemoAccountApi`, a local store with the same calls.
   The demo has its own entry, `apps/web/demo/main.dart`. The real entry does not import it.
2. **The store is one JSON text in `localStorage`** under `atode.demo.v1`.
   It starts from a fixture of made-up links on `.example` hosts.
   A text that the store cannot read gives the fixture again.
   When the browser refuses the storage, the changes stay in memory until a reload.
3. **Save, Mark read and Archive are demo-only controls** (coordinator, 2026-12-26).
   The real web app does not change links ([GH-99](gh-99-web-search.md)).
   `AppView` has one optional slot, `DemoParts`, for the banner, the save form and the row buttons.
   The real app leaves the slot empty, so it does not change.
   The banner says that the extension and the apps do these actions in Atode.
4. **No account actions.** The demo has no passkeys, no recovery email, no sign-out and no account data page.
   It shows sample devices. A person can revoke one. A new device gets a refusal.
5. **The app takes its base path from the page address.** The controller keeps addresses such as `/#sessions`.
   `AppController.href` puts the base path before them for links and for the browser history.
   The real app has the base `/`, so its addresses do not change.
6. **A Content Security Policy in `index.html` blocks the network.** It has `default-src 'none'` and
   `connect-src 'none'`, and permits only files of the same origin. The build checks the policy too.
   It also refuses a script that has a network call or names another host.
7. **The demo opens no page by itself.** The titles link to `.example` addresses, as in the real app.
   A click opens a new tab for a page that does not exist. The banner says that the pages are not real.
8. **The release of `web` attaches the bundle.** `releases.toml` names the task and the files.
   `release.yml` already builds and attaches what `releases.toml` names, so the workflow file does not change.

## Files of a release

- `atode-web-demo-<version>.zip`: the bundle, with `index.html` at the root of the ZIP.
- `SHA256SUMS`: the SHA-256 of the ZIP.

The same source and the same Dart SDK give the same ZIP bytes.

## Acceptance

The numbers follow the issue. A letter names one scenario of a criterion.

```gherkin
Scenario: GH147-AC1a Make no request to another host
  Given a static server has the demo bundle
  When a visitor opens the demo, each destination, a search and the archive
  Then each request of the browser goes to that server
  And each request is for a file of the bundle
```

```gherkin
Scenario: GH147-AC1b Refuse a bundle that needs another host
  Given a page or a stylesheet of the bundle names a file on another host
  When the build script checks the bundle
  Then the build fails and leaves no ZIP
```

```gherkin
Scenario: GH147-AC2a Show the sample links with the new navigation
  Given a visitor opens the demo for the first time
  When the page is ready
  Then Saved links is the current destination and shows the sample links
  And the top tabs show Saved links, Sessions and Settings
  And a banner says that this is a demo and that changes stay in this browser
```

```gherkin
Scenario: GH147-AC2b Use the drawer on a phone
  Given the viewport is less than 800 CSS pixels wide
  When the visitor opens the menu and selects Sessions
  Then the drawer closes and the sample sessions show
```

```gherkin
Scenario: GH147-AC3a Keep a saved link after a reload
  Given a visitor opened the demo
  When the visitor saves an address and reloads the page
  Then the new link is the first saved link
```

```gherkin
Scenario: GH147-AC3b Keep the read and archived states after a reload
  Given the demo shows an unread sample link
  When the visitor marks it as read, archives a second link and reloads the page
  Then the first link is read
  And the second link is in the archive
```

```gherkin
Scenario: GH147-AC3c Keep the changes of a session after a reload
  Given the demo shows a sample session
  When the visitor gives the session a new name and reloads the page
  Then the session has the new name and the same links
```

```gherkin
Scenario: GH147-AC3d Go back to the sample data
  Given a visitor changed the links of the demo
  When the visitor selects Reset demo
  Then the demo shows the sample links again
```

```gherkin
Scenario: GH147-AC3e Continue when the browser refuses the storage
  Given the browser refuses to store data or has text that is not valid
  When a visitor opens the demo and saves an address
  Then the demo shows the sample links and the new link
```

```gherkin
Scenario: GH147-AC4a Run under a base path
  Given a static server has the bundle at /projects/atode/demo/
  When a visitor selects Sessions, opens a session, goes back and reloads
  Then each address starts with /projects/atode/demo/
  And each page shows the correct destination
```

```gherkin
Scenario: GH147-AC4b Keep the addresses of the real app
  Given the real web app runs at the root address
  When a person selects each destination
  Then the addresses are the same as before the demo
```

```gherkin
Scenario: GH147-AC5 Attach the bundle to a web release
  Given releases.toml names the demo task and its files for the web component
  When the build of a web release runs
  Then it makes one ZIP with the version of apps/web/pubspec.yaml
  And SHA256SUMS has the SHA-256 of that ZIP
```

## Not in scope

- A deploy, and the page of the Genkan site.
- Analytics.
- Save, Mark read and Archive in the real web app.
