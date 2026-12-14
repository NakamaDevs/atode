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

## How we work

The owner set these rules on 2026-12-07. The method is spec-driven, test-driven,
and evidence-driven, all three.

### Spec first

Before you write code for a milestone, write a short spec in `docs/specs/`
and commit it. Start with a level-one heading for the feature.
Write each acceptance criterion in one fenced `gherkin` block.
Use the [Gherkin](https://cucumber.io/docs/gherkin/reference/) format
in [M1](../specs/m1-atode-core.md) and [M5](../specs/m5-extension-sync.md#settings).

For example, the Markdown for a single case looks like this.

````markdown
```gherkin
Scenario: M1-AC13 Remove fragments
  Given a URL includes a fragment
  When I normalize the URL
  Then the key has no fragment
```
````

- Start each `Scenario:` with the full criterion ID and a short name.
  Keep the ID stable so tests and evidence still refer to it.
- Put the starting state in `Given`, the action in `When` and the result
  in `Then`. Indent each step with two spaces. Use `And` or `But` to add
  detail. Indent table rows with four spaces and keep the column count fixed.
- Separate cases for the same criterion with one blank line inside its block.
  Repeat the ID and give each case a distinct name.
- Keep proof notes, links and release history outside the block.

`mise run lint:gherkin` checks this format offline and reports errors at the
Markdown line. `mise run verify` includes the check.
`mise run gherkin:export` checks the same files and writes one Cucumber
`.feature` file per spec to `build/gherkin/`. Edit only the Markdown.
The export uses the heading as the feature name. The named tests and manual
evidence still prove each criterion. Exporting does not run those tests.

For an independent check, run `gherkin-lint build/gherkin` from the repository
root after export. This optional check uses
[gherkin-lint](https://github.com/gherkin-lint/gherkin-lint) and
[.gherkin-lintrc](../../.gherkin-lintrc). The standard checks need only Python
to lint the scenarios.

### TDD at every level

- Each criterion maps to a test named after it, for example
  `test('M1-AC3: drops tracking parameters', ...)`.
- That test fails first. When it's practical, commit the failing test
  separately from the code that makes it pass, so the history shows red, then
  green.
- For M3 and M5, write the failing puppeteer E2E test before the extension
  code.

### Local gates, no CI per push, no pull requests

- `mise run verify` is the gate for every step. The prek `pre-push` hook runs
  it, so a push can't skip it. It runs format, analyze, the unit tests, and the
  `-p vm,chrome` package tests.
- `mise run e2e` is the end-to-end gate. It runs locally with the local Chrome,
  and it isn't part of `verify` or CI. Run it before every release.
- CI runs only on `workflow_dispatch` and on tags that match
  `chrome-extension-v*`. It's a final check once per release, not a gate for
  each push. Don't watch CI after each push.
- Delivery is `solo`: commit and push to `main`. No pull requests.

### E2E in Dart (local)

`mise run e2e` uses the pub package `puppeteer` (3.29.0) to launch the local
Chrome with `--load-extension` on the built extension (`headless: new`
supports extensions). The test finds the service worker target, saves a real
page through the extension, opens `chrome-extension://<id>/popup.html`, and
checks that the link is listed once, also after a second save. Save its
output as evidence.

### Native UI acceptance on macOS (local)

Page automation can't click the toolbar button or the right-click menu.
[agent-desktop](https://github.com/vercel-labs/agent-desktop) drives them
through the macOS accessibility tree. Pin v1.3.1 (2026-11-13), not v1.4.0
(2026-12-01), because of the 7-day supply-chain rule. A script clicks the Atode
toolbar button, uses **Save to Atode** from the context menu, opens the popup,
and saves the accessibility snapshots and screenshots as evidence. It runs
locally, never in CI.

### Code review (local)

When a milestone's boxes are ticked, run the `code-review` skill on the
milestone diff (`git diff <first commit of the milestone>^..HEAD`). Fix the real
findings in new commits, then run `mise run verify` again. M0 had no review, so
the first review covers M0 and M1 together.

The review is local only. Never post review findings to GitHub: no PR
reviews, and no issue comment for each finding.

### Evidence

- Every milestone comment on issue #1 has a table that lists each acceptance
  criterion with the test or artifact that proves it. A criterion with no proof
  is listed as not verified.
- The comment cites the local `mise run verify` output, and the `mise run e2e`
  and agent-desktop evidence when the milestone has them. The review gets one
  line at most, for example "Local review found 3 issues, all fixed."
- A release is cut only when `mise run e2e` passes. The release has the same
  criteria table, links the evidence, lists what wasn't verified, and attaches
  the E2E output and the agent-desktop evidence next to the zip.

## Milestones

Each milestone ends with `mise run verify` passing locally and a push to
`main`. Tick the box in this file in the same commit. Then do the local code
review and post the milestone comment with its evidence table.

### M0. Toolchain
- [x] Pin Dart in `mise.toml` (latest stable that Serverpod 3.4.x and Jaspr
      0.23.x accept) and update `mise.lock` for linux-x64 and macos-arm64.
- [x] Root `pubspec.yaml` as a pub workspace.
- [x] `mise run verify` runs `dart format --set-exit-if-changed`,
      `dart analyze --fatal-infos`, and the tests of every package.
- [x] CI installs Dart and Chrome so `-p chrome` tests run.

### M1. `atode_core`
- [x] `Link` entity: url, normalized url, title, savedAt, tags, favorite,
      readAt, archivedAt, source.
- [x] Spec `docs/specs/m1-atode-core.md`. The `Link` entity came before this
      rule, so the spec covers it too, and its tests get criterion names.
- [x] URL normalization and duplicate key: lower-case scheme and host, drop
      default ports, fragments, and tracking parameters (`utm_*`, `fbclid`,
      `gclid`, and similar), keep the rest of the query in a stable order.
- [x] JSON round-trip.
- [x] Tests first. They pass on the VM and in Chrome.
- [x] Local code review of M0 and M1, fixes committed, `verify` passes.

### M2. `atode_sync`
- [x] Spec `docs/specs/m2-atode-sync.md`.
- [x] `LinkStore` interface (save, list, update, delete) and an in-memory
      implementation that deduplicates by the core key.
- [x] `SyncBackend` interface, no implementation yet.
- [x] Tests on the VM and in Chrome.
- [x] Local code review of M2, fixes committed, `verify` passes.

### M3. Extension that saves locally (release v0.1.0)
- [x] Spec `docs/specs/m3-chrome-extension.md`.
- [x] Failing puppeteer E2E test and `mise run e2e`, written before the
      extension code. It builds the extension, loads it in the local Chrome,
      saves a real page through the service worker, opens the popup, and checks
      one entry after two saves.
- [x] `apps/chrome_extension` with `manifest.json` (MV3, `action`,
      `contextMenus`, `storage`, `tabs`/`activeTab`).
- [x] `web/background.dart`: the toolbar click opens the popup, which asks the
      worker to save the tab, and a "Save to Atode" context menu saves through
      the worker. The worker writes through a `chrome.storage.local`
      implementation of `LinkStore` and shows a badge.
- [x] Jaspr popup in client mode: recent links, open, mark read, archive,
      delete.
- [x] `mise run extension:build` writes `apps/chrome_extension/build/` and
      `mise run extension:zip` writes `atode-chrome-extension-<version>.zip`.
- [x] `mise run e2e` passes. Save its output as evidence.
- [x] agent-desktop v1.3.1 acceptance script on macOS: toolbar button, context
      menu, popup. Save the snapshots and screenshots as evidence.
- [x] Local code review of M3, fixes committed, `verify` and `e2e` pass.
- [x] CI on the release tag runs `verify` and builds the zip as a final check.
      Release `chrome-extension-v0.1.0` on GitHub with the zip, the E2E output,
      the agent-desktop evidence, the criteria table, and short notes on how to
      load it.

### M4. Serverpod backend
- [x] Spec `docs/specs/m4-serverpod-backend.md`.
- [x] `packages/atode_server` and `packages/atode_client` (Serverpod 3.4.x).
- [x] `Link` table with a unique index on the duplicate key from
      `atode_core`. Endpoints `save` and `list` (cursor pagination).
- [x] Postgres for development in Docker (OrbStack). Serverpod tests with
      `serverpod_test`.
- [x] A single-user API token for now. Multi-tenant auth is a later issue.
- [x] Local code review of M4, fixes committed, `verify` passes.

### M5. Extension sync (release v0.2.0)
- [x] Spec `docs/specs/m5-extension-sync.md`.
- [x] Failing puppeteer E2E for sync, written before the code, against a real
      Serverpod server and Postgres in Docker. Part of `mise run e2e`.
- [x] Options page: server URL and token, stored in `chrome.storage.local`.
- [x] `ServerpodSyncBackend` pushes local links and pulls new ones. Local save
      still works with no server or no network.
- [x] `mise run e2e` passes, including sync. Save its output as evidence.
- [x] agent-desktop acceptance on macOS for the options page and sync.
- [x] Local code review of M5, fixes committed, `verify` and `e2e` pass.
- [x] CI on the release tag passes. Release `chrome-extension-v0.2.0` with the
      zip and the same evidence as v0.1.0.

### M6. Extension icon (release v0.3.0)
Issue [#8](https://github.com/NakamaDevs/atode/issues/8).
- [x] Spec `docs/specs/m6-extension-icon.md`.
- [x] Failing tests for the manifest icons, the PNGs, and the build check,
      written before the icon.
- [x] One SVG source, PNGs at 16, 32, 48, and 128 px from
      `mise run icons:build`, and `icons` and `action.default_icon` in the
      manifest.
- [x] `mise run e2e` and `mise run acceptance:desktop` pass. The evidence has
      the icon in the toolbar and in the context menu.
- [x] Local code review of M6, fixes committed, `verify` and `e2e` pass.
- [x] Release `chrome-extension-v0.3.0` with the zip and the evidence.

## Out of scope here

GoodLinks importer, Flutter app, Jaspr web app, CloudKit, deploying the server
to exe.dev, the Chainguard image, and Chrome Web Store publishing. Each gets
its own issue.
