# Chrome extension plan

Issue: [#1](https://github.com/NakamaDevs/atode/issues/1). Research:
[2026-12-07-dart-chrome-extension.md](../research/2026-12-07-dart-chrome-extension.md).

The goal is a Chrome extension, written in Dart, that we can release as soon
as possible. We get there in small releasable steps. The first release works
without a server. Links are saved in the browser, and sync with Serverpod comes
in the next release. That's the local-first design we want anyway, and it gets
a zip into people's hands sooner.

Dart is settled for the extension. Don't propose TypeScript.

## Options we looked at

| Area | Options | Choice | Why |
|---|---|---|---|
| Popup UI | Jaspr client mode, Flutter web, plain `package:web` | Jaspr client mode | Real HTML, small output, same stack as the web app. Flutter web stays a fallback if we later want shared widgets. |
| `chrome.*` APIs | `chrome_extension` package, our own `dart:js_interop` bindings | `chrome_extension` 0.6.0 | Typed, maintained (2026-11-02). Write a small binding ourselves only for an API it lacks. |
| Compiler | dart2js, dart2wasm | dart2js | Proven in MV3 (Google's Dart Debug Extension). dart2wasm is allowed with `'wasm-unsafe-eval'`, so we can try it later. |
| Storage in v0.1 | `chrome.storage.local`, IndexedDB | `chrome.storage.local` | Simple, works in the worker and the popup, enough for thousands of links. |
| Sync | Serverpod, CloudKit | Serverpod first (v0.2) | Testable without Apple tooling. CloudKit is a later adapter behind `SyncBackend`. |

## Constraints

- **MV3 service worker.** Register every listener synchronously in `main()`.
  Never after an `await`. The worker stops when idle and restarts on events.
- **No dynamic `import()` in the worker.** So no deferred imports in
  `background.dart`.
- **No remote code.** Everything ships in the zip.
- **CSP.** Extension pages allow only `script-src 'self'` (plus
  `'wasm-unsafe-eval'`). No inline scripts. If Jaspr's `index.html` has one,
  move it to a file.
- **Shared packages stay pure Dart.** No `dart:io`, `dart:html`, or Flutter in
  `packages/`. Their tests run with `dart test -p vm,chrome`.
- **One workspace resolution.** If Serverpod and Jaspr clash on a dependency,
  write it down in issue #1 before splitting the workspace.

## Milestones

Each milestone ends with `mise run verify` passing locally, a push to `main`,
and green CI. Tick the box in this file in the same commit.

### M0. Toolchain
- [x] Pin Dart in `mise.toml` (latest stable that Serverpod 3.4.x and Jaspr
      0.23.x accept) and update `mise.lock` for linux-x64 and macos-arm64.
- [ ] Root `pubspec.yaml` as a pub workspace.
- [ ] `mise run verify` runs `dart format --set-exit-if-changed`,
      `dart analyze --fatal-infos`, and the tests of every package.
- [ ] CI installs Dart and Chrome so `-p chrome` tests run.

### M1. `atode_core`
- [ ] `Link` entity: url, normalized url, title, savedAt, tags, favorite,
      readAt, archivedAt, source.
- [ ] URL normalization and duplicate key: lower-case scheme and host, drop
      default ports, fragments, and tracking parameters (`utm_*`, `fbclid`,
      `gclid`, and similar), keep the rest of the query in a stable order.
- [ ] JSON round-trip.
- [ ] Tests first. They pass on the VM and in Chrome.

### M2. `atode_sync`
- [ ] `LinkStore` interface (save, list, update, delete) and an in-memory
      implementation that deduplicates by the core key.
- [ ] `SyncBackend` interface, no implementation yet.
- [ ] Tests on the VM and in Chrome.

### M3. Extension that saves locally (release v0.1.0)
- [ ] `apps/chrome_extension` with `manifest.json` (MV3, `action`,
      `contextMenus`, `storage`, `tabs`/`activeTab`).
- [ ] `web/background.dart`: action click and a "Save to Atode" context menu
      save the tab through a `chrome.storage.local` implementation of
      `LinkStore`. Show a badge on success.
- [ ] Jaspr popup in client mode: recent links, open, mark read, archive,
      delete.
- [ ] `mise run extension:build` writes `apps/chrome_extension/build/` and
      `mise run extension:zip` writes `atode-chrome-extension-<version>.zip`.
- [ ] Manual check: load unpacked in Chrome, save a tab, see it in the popup,
      save it again and still see one entry. Write down what you checked.
- [ ] CI builds the zip. Release `chrome-extension-v0.1.0` on GitHub with the
      zip attached and short notes on how to load it.

### M4. Serverpod backend
- [ ] `packages/atode_server` and `packages/atode_client` (Serverpod 3.4.x).
- [ ] `Link` table with a unique index on the duplicate key from
      `atode_core`. Endpoints `save` and `list` (cursor pagination).
- [ ] Postgres for development in Docker (OrbStack). Serverpod tests with
      `serverpod_test`.
- [ ] A single-user API token for now. Multi-tenant auth is a later issue.

### M5. Extension sync (release v0.2.0)
- [ ] Options page: server URL and token, stored in `chrome.storage.local`.
- [ ] `ServerpodSyncBackend` pushes local links and pulls new ones. Local save
      still works with no server or no network.
- [ ] Release `chrome-extension-v0.2.0`.

## Out of scope here

GoodLinks importer, Flutter app, Jaspr web app, CloudKit, deploying the server
to exe.dev, the Chainguard image, and Chrome Web Store publishing. Each gets
its own issue.
