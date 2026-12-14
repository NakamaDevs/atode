# GH-17 spec: move the local store and sync loop to a shared package

Issue: [#17](https://github.com/NakamaDevs/atode/issues/17).
Parent spec: [v2-mobile-app.md](v2-mobile-app.md), criteria V2-AC1 and
V2-AC2. This spec adds the detail that those two criteria leave open, and
brings them up to date with #7 (M11) and #38.
Release: a `chrome-extension-v` patch release. Milestone: Mobile app v1.

Status: ready. #38 is closed and in `chrome-extension-v0.6.0`. On
2026-12-09 the coordinator ordered the build to start. The owner gave no
answer to the two open questions, so the build uses the recommended
answers (see "Open questions for the owner").

## Goal

The Chrome extension and the coming mobile app save and sync links with the
same Dart code. A fix to the sync loop lands once and reaches both. The
extension behaves exactly as before: every M3, M5, and M11 check passes with
no change.

## What changed since the v2 spec

- The v2 spec says "changes and deletes wait for #7". #7 (M11) adds them:
  `LinkSyncer` now keeps a `changes` queue next to `pending`, and the
  backend pushes link states through `link.update`. The move takes that
  code too.
- #38 adds backoff, pacing, and a debounce to the sync. The owner ordered
  #38 before #17, so the package starts with them.
- #27 adds GitHub sign-in for clients. It still ends with a server URL and
  a token, so the settings interface below holds for it.

## Scope and non-goals

In scope, moved from `apps/chrome_extension/lib/src` to
`packages/atode_local`:

- `StorageArea`, the key-value interface.
- `SerialLock`, because `LinkSyncer` uses it. The extension still gives the
  same lock to the syncer and to its popup commands (M11-AC17).
- `ChromeStorageLinkStore`, renamed `StorageAreaLinkStore`, because it
  depends only on `StorageArea`.
- `LinkSyncer`, `SyncStateStore`, and their pending link and change queue,
  with `readSyncView` and `describeSyncError`.
- `LinkSaver`, with a new save call `save(url:, title:)` that returns a
  `SaveOutcome`. The caller gives the `LinkSource`. `SaveOutcome` has no
  badge text in the package.
- `SyncSettingsStore` as an interface, plus `StorageAreaSyncSettings`, the
  implementation the extension uses today.
- Their unit tests, and `FakeStorageArea` as a test helper in
  `package:atode_local/testing.dart`, so the extension tests can use it too.

Stays in the extension: `chrome_api.dart`, the `chrome.storage` area, the
`Badge`, Options, the popup, and the worker commands. A new extension class,
`TabSaver`, holds `saveTab({tabId})` and `saveFromMenu`. It calls the
package `LinkSaver` with `LinkSource.chromeExtension` and shows the badge.
The badge text of each outcome stays the same.

Non-goals:

- The mobile app and its `flutter_secure_storage` settings (#18 to #20).
- Any change in behavior. A test that must change to pass is a sign that
  the move changed behavior.
- A new storage format. The keys in `chrome.storage.local` stay the same,
  so an installed extension keeps its links, queue, and token.

## Decisions

1. **A new package, `packages/atode_local`.** It cannot go into
   `atode_sync`: `LinkSyncer` uses `atode_client`, and `atode_client`
   already depends on `atode_sync`, so that would make a cycle. The new
   package depends on `atode_core`, `atode_sync`, and `atode_client`, all
   pure Dart.
2. **Pure Dart only.** The package imports no `dart:io`, `dart:html`,
   `dart:js_interop`, `package:web`, or Flutter. `serverpod_client` picks
   its HTTP code by conditional import, so it works in the browser and on
   mobile.
3. **The settings store is an interface** with the methods it has today:
   `read()`, `write(settings)`, and `clear()`. The extension keeps today's
   class as `StorageAreaSyncSettings`, under the key `atode.settings.v1`. The mobile app will give its own.
4. **Same keys, same JSON.** The store and the queue keep their storage
   keys and JSON shapes. A test reads a snapshot of today's storage and
   checks that the moved code reads it the same way.

## Acceptance criteria

V2-AC1 and V2-AC2 stay the criteria of record. These make them exact. A test
proves a criterion when its name starts with the criterion ID.

```gherkin
Scenario: GH17-AC1 Keep the shared library portable
  Given packages/atode_local contains the shared code
  When the check reads all imports in lib/
  Then none use dart:io, dart:html, dart:js_interop, package:web or package:flutter
```

Proof: a unit test in the package that
reads the source files. (V2-AC1)

```gherkin
Scenario: GH17-AC2 Run the store contract in the package
  Given StorageAreaLinkStore uses FakeStorageArea
  When the package runs the M2 linkStoreContract suite
  Then every contract test passes
```

Proof: package unit test in `verify`. (V2-AC1)

```gherkin
Scenario: GH17-AC3 Keep the sync tests unchanged
  Given LinkSyncer moved to the shared package
  When the package runs the M5, M11 and #38 sync tests
  Then they pass with the original assertions
```

Proof: package unit tests in `verify`; the diff of each moved test
shows only import changes and the new class names. One exception: a #38
test checked the popup text through `PopupController`, which stays in the
extension. In the package it checks the view fields, and
`popup_controller_test.dart` still checks the text of that view. (V2-AC1)

```gherkin
Scenario: GH17-AC4 Save independently of the browser
  Given the package exposes LinkSaver
  When I save a URL and title
  Then it stores the link and tells the syncer
  And its API has no badge or tab ID
```

Proof: package unit test. (V2-AC1)

```gherkin
Scenario: GH17-AC5 Read settings through an interface
  Given a fake store implements SyncSettingsStore
  When the syncer runs
  Then it reads the URL and token only through the interface
```

Proof: package unit test. (V2-AC1)

```gherkin
Scenario: GH17-AC6 Read existing extension data
  Given an old chrome.storage.local snapshot holds links, a queue, changes and settings
  When the moved code reads the snapshot
  Then it finds every link, queue item, change and setting
```

Proof: package unit test with the snapshot as a fixture. The fixture holds
a fake token.

```gherkin
Scenario: GH17-AC7 Preserve extension behavior
  Given the extension uses the shared package
  When I run mise run e2e
  Then every M3, M5 and M11 check passes unchanged
```

Proof: local E2E. (V2-AC2)

```gherkin
Scenario: GH17-AC8 Remove duplicate classes
  Given the move to the shared package is complete
  When I inspect the extension's lib/src
  Then no copy of the moved classes remains
```

Proof: a unit test that fails when a moved
class, type, or top-level function name is declared in the extension.

## End outputs

- `packages/atode_local` with `pubspec.yaml`, `CHANGELOG.md`, and tests,
  added to the root workspace.
- The extension depends on it. `releases.toml` adds `packages/atode_local`
  to the `chrome-extension` watch list.
- A `chrome-extension-v` patch release through the release workflow, with
  `evidence/<tag>/NOTES.md` and the E2E output.

## Validation plan

Tests that fail first: GH17-AC1 (the import check, red until the package
exists), AC6 (the storage snapshot), and AC8 (the duplicate check). The
moved tests (AC2 to AC5) prove that the move keeps behavior; each must fail
when its code is broken by hand.

The full proof is the local E2E (GH17-AC7), which runs the real extension in
Chrome against a local server.

Not automatic: an installed extension that updates in place. The owner
loads the release unpacked into the Lecksfrawen profile and checks that the
saved links and the token are still there.

## Security

- No change to where the extension keeps its token.
- The interface lets mobile keep the token out of the links file, as the v2
  spec requires.
- Test fixtures use fake tokens only.

## Dependencies and order

- After #7 (M11) and #38. Both change `LinkSyncer`. Moving it while they are
  open would make each of them rebase onto a move.
- Before #18 to #20, which use the package.
- #27 changes Options and sign-in, not the moved classes. If it lands first,
  nothing changes here. If it lands later, it imports the settings
  interface from the package.

## Risks

- **A hidden Chrome dependency.** A moved file could rely on a JS type
  through the extension. GH17-AC1 catches an import. `dart test -p vm` in
  the package catches a JS type at compile time.
- **A storage key changes by mistake.** Users would lose their queue.
  GH17-AC6 catches it.
- **Other agents edit the same files.** #7 and #38 edit `LinkSyncer`. The
  move waits for both, and it lands in one commit with no other change.

## Open questions for the owner

Neither question has an owner answer. The build uses both recommendations,
because the coordinator ordered the start on 2026-12-09. Both names are
internal, and a rename later changes no stored data.

1. **The package name.** Used: `atode_local`. Recommendation: `atode_local`, for "the local
   store and sync loop of a client". Other options: `atode_client_sync`, or
   `atode_offline`.
2. **Rename `ChromeStorageLinkStore` to `StorageAreaLinkStore`?** Used:
   yes. Recommendation: yes. Nothing in it is Chrome-specific, and the mobile app
   would use a "Chrome" class otherwise. The storage keys do not change.
