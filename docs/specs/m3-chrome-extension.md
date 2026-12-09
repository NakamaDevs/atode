# M3 spec: Chrome extension that saves locally

Issue: [#1](https://github.com/NakamaDevs/atode/issues/1). Plan:
[M3](../plans/2026-12-07-chrome-extension.md#m3-extension-that-saves-locally-release-v010).
Release: `chrome-extension-v0.1.0`.

The extension lives in `apps/chrome_extension`. It is Dart only: the service
worker compiles with dart2js, and the popup is Jaspr in client mode. Links stay
in `chrome.storage.local`. There is no server and no sync in M3.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. The local E2E (`mise run e2e`, puppeteer 3.29.0 with the
local Chrome) and the agent-desktop v1.3.1 acceptance on macOS prove the
criteria that need a real browser. They run locally only, not in `verify` or
CI.

## Storage

The store logic sits on a small `StorageArea` interface (`get` and `set` of
JSON values for one key). The extension adapts `chrome.storage.local` to it.
Unit tests use an in-memory area that waits before each read and write, the
way `chrome.storage.local` does.

**M3-AC1.** Given `ChromeStorageLinkStore` over the waiting in-memory area,
when the M2 `linkStoreContract` suite runs, then every test passes (M2-AC1 to
M2-AC10 and M2-AC13). Proof: unit test.

**M3-AC2.** Given a store that saved links, when a new store opens the same
area (as after a service worker restart), then it lists the same links. All
links live under one key, `atode.links.v1`, as a map from normalized url to
`Link.toJson`. Proof: unit test.

**M3-AC3.** Given stored data with an entry that `Link.fromJson` rejects, when
the store lists links, then it leaves that entry out, and a later write keeps
the entry unchanged. Given a stored value that is not a JSON object, then every
method throws `FormatException` and the store writes nothing. Proof: unit test.

## Service worker

The worker owns every write. The popup reads `chrome.storage.local` directly,
but it sends saves and changes to the worker as `chrome.runtime` messages. So
the store's write queue (M2-AC13) covers every writer.

A toolbar button with a popup never fires `action.onClicked` in MV3. So a
toolbar click opens the popup, and the popup asks the worker to save the
current tab. The click grants `activeTab`, so the popup can read the tab's url
and title. The popup saves only when it opens as the toolbar popup, not when it
opens as a page in a tab.

**M3-AC4.** Given an `http` or `https` tab, when the user clicks the toolbar
button, then the popup opens, the worker saves the tab url and title with
source `chromeExtension`, and the badge on that tab shows `✓` for a new link or
`=` for a link that was already saved. The popup shows the same result. Proof:
E2E through the save hook (M3-AC8), and agent-desktop for the real click.

**M3-AC5.** Given any page, when the user picks "Save to Atode" from the
context menu, then the worker saves the page, as in M3-AC4. On a link, it saves
the link url with an empty title. Proof: unit test of the save logic, and
agent-desktop for the real menu.

**M3-AC6.** Given a tab whose url is not `http` or `https` (for example
`chrome://extensions`), when the user saves it, then nothing is stored and the
badge shows `!`. Proof: unit test of the save logic, and E2E.

**M3-AC7.** Given the worker stopped while idle, when an event comes, then
Chrome starts it, the message and menu listeners are registered, and a save
works. The worker registers every listener synchronously at the start of
`main()`. Proof: E2E stops the worker through the Chrome DevTools Protocol,
waits until Chrome lists no worker, wakes it with a `runtime.sendMessage` from
an extension page, checks the reply and `hasListeners` on `runtime.onMessage`
and `contextMenus.onClicked`, and saves again. A wake caused by a real
context-menu click after idle is checked only by hand (not automated).

**M3-AC8.** The worker sets `globalThis.atodeSaveTab(tab)` to the same
handler the popup's save message uses. It returns a promise. `tab` has the `id`, `url`, and `title` of
a Chrome tab. Only code inside the worker can call it. The E2E uses
it, because puppeteer cannot click the native toolbar, and without a user
gesture the worker cannot read a tab's url. Proof: E2E.

## Popup

**M3-AC9.** Given saved links, when the user opens the popup, then it lists
unarchived links newest first. Each row shows the title (or the url when the
title is empty) and the host. With no links, it says "No links saved yet."
Proof: unit tests in `popup_controller_test.dart` (rows, labels, hosts), E2E
(empty state, one row), and M3-AC14 (newest first in the real popup).

**M3-AC10.** Given a row in the popup, when the user picks open, mark read (or
mark unread), archive, or delete, then the extension opens the url in a new
tab, toggles `readAt`, hides the link from the list, or removes it from
storage. Changes go through the worker. Nothing asks for confirmation. Proof:
E2E.

## Build and package

**M3-AC11.** Given the sources, when `mise run extension:build` runs, then
`apps/chrome_extension/build/` holds `manifest.json`, the compiled worker, and
the popup files. The manifest is MV3 with the version from `pubspec.yaml` (`0.1.0` at M3), permissions exactly
`storage`, `contextMenus`, and `activeTab`, and no host permissions. No HTML
file has an inline script, because the MV3 policy blocks it. Proof:
`scripts/extension_build.py check`, which `build` runs too, its tests in
`scripts/test_extension_build.py`, and E2E (Chrome loads it).

Since #38 the permissions also include `alarms`, for a sync retry after a
`429` that waits longer than a worker timer can (GH38-AC8). Chrome shows no
install warning for it.

**M3-AC12.** Given a build, when `mise run extension:zip` runs, then
`build/atode-chrome-extension-<version>.zip` (`0.1.0` at M3) holds the build files at its root,
and the same build gives the same bytes. Proof: `scripts/test_extension_build.py`
and the archive listing.

## End to end

**M3-AC13.** Given a fresh Chrome profile with the built extension installed through
the DevTools `Extensions.loadUnpacked` command (branded Chrome ignores
`--load-extension`),
when the E2E saves a real local page twice through the worker and opens the
popup, then the popup shows exactly one entry for that page. Proof: E2E.

**M3-AC14.** Given macOS and agent-desktop v1.3.1, when the acceptance script
clicks the toolbar button, uses the context menu, and opens the popup, then
each step shows the expected result: the first toolbar click shows "Saved."
and stores the page, "Save to Atode" on a link stores the link target with an
empty title, the next toolbar click shows "Already saved." with two links
(newest first), and "Mark read" in the popup sets `readAt`. Proof:
`mise run acceptance:desktop` (`scripts/acceptance_desktop.py`, local only),
with snapshots, screenshots, and a step log in `build/evidence/m3-desktop/`.
It runs a separate headed Chrome with a fresh temporary profile. The toolbar
clicks are physical clicks. The popup button uses the accessibility press,
because a physical click on it did not register in a hand run.

**M3-AC15.** Given the extension Dart tests, when `mise run verify` runs, then
they pass. Proof: the verify output.
