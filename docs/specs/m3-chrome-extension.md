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

```gherkin
Scenario: M3-AC1 Pass the shared store contract
  Given ChromeStorageLinkStore uses the waiting in-memory area
  When the M2 linkStoreContract suite runs
  Then all tests for M2-AC1 to M2-AC10 and M2-AC13 pass
```

Proof: unit test.

```gherkin
Scenario: M3-AC2 Keep links across worker restarts
  Given one store saved links
  When a new store opens the same area
  Then it lists the same links
  And one key, atode.links.v1, maps normalized URLs to Link.toJson values
```

Proof: unit test.

```gherkin
Scenario: M3-AC3 Isolate an unreadable entry
  Given Link.fromJson rejects one stored entry
  When the store lists links and later writes a change
  Then the list omits the bad entry
  And the write leaves that entry unchanged

Scenario: M3-AC3 Reject a malformed store
  Given the stored value is not a JSON object
  When I call any store method
  Then it throws FormatException
  And the store writes nothing
```

Proof: unit test.

## Service worker

The worker owns every write. The popup reads `chrome.storage.local` directly,
but it sends saves and changes to the worker as `chrome.runtime` messages. So
the store's write queue (M2-AC13) covers every writer.

A toolbar button with a popup never fires `action.onClicked` in MV3. So a
toolbar click opens the popup, and the popup asks the worker to save the
current tab. The click grants `activeTab`, so the popup can read the tab's url
and title. The popup saves only when it opens as the toolbar popup, not when it
opens as a page in a tab.

Since #101, the popup saves nothing when it opens. "Save this page" in the
popup saves the tab. See
[gh-101-open-without-save.md](gh-101-open-without-save.md).

```gherkin
Scenario: M3-AC4 Save a tab from the toolbar
  Given I have an http or https tab
  When I click the toolbar button
  And I click "Save this page" in the popup
  Then the worker saves the tab URL and title with source chromeExtension
  And the tab badge shows "✓" for a new link or "=" for a duplicate
  And the popup shows the same result
```

Proof: E2E through the save hook (M3-AC8), and agent-desktop for the real
click.

```gherkin
Scenario: M3-AC5 Save a page from the context menu
  Given I am on a page
  When I choose "Save to Atode" on the page
  Then the worker saves the page as in M3-AC4

Scenario: M3-AC5 Save a link from the context menu
  Given the page contains a link
  When I choose "Save to Atode" on the link
  Then the worker saves the link URL with an empty title
```

Proof: unit test of the save logic, and
agent-desktop for the real menu.

```gherkin
Scenario: M3-AC6 Reject an unsupported tab
  Given the tab URL is neither http nor https, for example chrome://extensions
  When I try to save the tab
  Then the worker stores nothing
  And the badge shows "!"
```

Proof: unit test of the save logic, and E2E.

```gherkin
Scenario: M3-AC7 Resume work after an idle stop
  Given Chrome stopped the idle worker
  When an event arrives
  Then Chrome starts the worker
  And the worker registers all listeners synchronously at the start of main()
  And the message and menu listeners handle a save
```

Proof: E2E stops the worker through the Chrome DevTools Protocol,
waits until Chrome lists no worker, wakes it with a `runtime.sendMessage` from
an extension page, checks the reply and `hasListeners` on `runtime.onMessage`
and `contextMenus.onClicked`, and saves again. A wake caused by a real
context-menu click after idle is checked only by hand (not automated).

```gherkin
Scenario: M3-AC8 Expose the save handler inside the worker
  Given tab has the id, url and title of a Chrome tab
  When the E2E test calls globalThis.atodeSaveTab(tab) inside the worker
  Then it uses the popup save message handler and returns a promise
  And only code inside the worker can call it
```

Puppeteer cannot click the native toolbar. Without a user gesture the worker
cannot read a tab's URL.

Proof: E2E.

## Popup

```gherkin
Scenario: M3-AC9 List saved links in the popup
  Given I have saved links
  When I open the popup
  Then it lists unarchived links newest first
  And each row shows the host and the title, or the URL for an empty title

Scenario: M3-AC9 Show an empty library
  Given no links are available
  When I open the popup
  Then it says "No links saved yet."
```

Proof: unit tests in `popup_controller_test.dart` (rows, labels, hosts), E2E
(empty state, one row), and M3-AC14 (newest first in the real popup).

```gherkin
Scenario: M3-AC10 Act on a popup row
  Given a link appears in the popup
  When I choose a row action
  Then Open opens the URL in a new tab
  And Mark read and Mark unread toggle readAt
  And Archive hides the link from the list
  And Delete removes it from storage
  And the worker handles changes without confirmation
```

Proof: E2E.

## Build and package

```gherkin
Scenario: M3-AC11 Build the M3 extension
  Given the M3 source is available
  When I run mise run extension:build
  Then apps/chrome_extension/build/ holds manifest.json, the compiled worker and the popup files
  And the MV3 manifest uses version 0.1.0 from pubspec.yaml
  And it requests only storage, contextMenus and activeTab, with no host permissions
  And no HTML file contains an inline script
```

Proof: `scripts/extension_build.py check`, which `build` runs too, its tests
in `scripts/test_extension_build.py`, and E2E (Chrome loads it).

Since #38 the permissions also include `alarms`, for a sync retry after a
`429` that waits longer than a worker timer can (GH38-AC8). Chrome shows no
install warning for it.

```gherkin
Scenario: M3-AC12 Produce a repeatable archive
  Given the extension build has version 0.1.0 at M3
  When I run mise run extension:zip
  Then build/atode-chrome-extension-<version>.zip holds the build files at its root
  And the same build gives identical bytes
```

Proof: `scripts/test_extension_build.py`
and the archive listing.

## End to end

```gherkin
Scenario: M3-AC13 Show one entry after two real saves
  Given a fresh Chrome profile loads the build through DevTools Extensions.loadUnpacked
  When the E2E test saves a real local page twice through the worker and opens the popup
  Then the popup shows exactly one entry for that page
```

Branded Chrome ignores `--load-extension`.

Proof: E2E.

```gherkin
Scenario: M3-AC14 Save and mark links from the macOS toolbar
  Given the M3 acceptance script uses agent-desktop v1.3.1 on macOS
  When it clicks the toolbar button, saves a link from the context menu and reopens the popup
  Then the first click stores the page and shows "Saved."
  And "Save to Atode" stores the target with an empty title
  And the second click shows "Already saved." and two links, newest first

Scenario: M3-AC14 Mark a saved link as read
  Given the macOS acceptance script has opened the popup with both links
  When it selects "Mark read" for a link
  Then the link has a readAt value
```

Proof: `mise run acceptance:desktop` (`scripts/acceptance_desktop.py`, local
only), with snapshots, screenshots, and a step log in
`build/evidence/m3-desktop/`. It runs a separate headed Chrome with a fresh
temporary profile. The toolbar clicks are physical clicks. The popup button
uses the accessibility press, because a physical click on it did not
register in a hand run.

```gherkin
Scenario: M3-AC15 Verify extension code
  Given the extension Dart tests are available
  When I run mise run verify
  Then the extension tests pass
```

Proof: the verify output.
