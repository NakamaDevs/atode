# GH-131 spec: a different icon and name for the local extension builds

Issue: [#131](https://github.com/NakamaDevs/atode/issues/131). Component:
`chrome-extension`. Related: M6 ([m6-extension-icon.md](m6-extension-icon.md)),
#84 ([gh-84-chrome-web-store.md](gh-84-chrome-web-store.md)), and #101
([gh-101-open-without-save.md](gh-101-open-without-save.md)).

## Problem

One Chrome profile can hold the Store extension and an unpacked build at the
same time, because their IDs differ:

- An unpacked build keeps the manifest `key`. Its ID is
  `hcmmleoimidfhekojfiemiehkocohfod`.
- The Store ZIP has no `key`. The Store gives it its own ID.

Both have the name "Atode" and the same icon. A person cannot tell them apart
in the toolbar, the extension menu, or `chrome://extensions`.

## Decisions

1. **Local builds get the dev look. Release ZIPs keep the Store look.** The
   owner decided this on 2026-12-24.

   | Build | Manifest `key` | Name | Icon |
   |---|---|---|---|
   | `extension:build`, `extension:build:dev` (the local unpacked builds) | yes | `Atode Dev` | the dev icon |
   | The GitHub release ZIP (`extension:zip`) | yes | `Atode` | the default icon |
   | The Store ZIP (`extension:store-zip`, `extension:release`) | no | `Atode` | the default icon |

   The GitHub release ZIP keeps the `hcmm…` ID, but it looks like the Store
   install.
2. **`web/` holds the default identity.** `web/manifest.json` and `web/icons/`
   have the default name, title, and icons. The build adds ` Dev` to the name
   and to the title, and it replaces the bytes of the icons. The two release
   ZIPs reverse these changes. The text is in one place only.
3. **The icon paths do not change.** Each build has `icons/atode-<size>.png`.
   The dev PNGs are in `apps/chrome_extension/icon/dev/`, which no build
   copies as a folder.
4. **The title stays "Atode".** #101 set it (decision 5), because a click on
   the button does not save. A local build has the title "Atode Dev". The
   worker reads the title and the name from the manifest when it changes the
   tooltip. So the tooltip stays correct after a warning.
5. **The pages read the name from the manifest** with
   `chrome.runtime.getManifest()`. No compile-time define is necessary, so
   the JavaScript of a local build and of the release ZIPs is the same.

## Acceptance criteria

```gherkin
Scenario: GH131-AC1 Draw a dev icon that differs from the default icon
  Given apps/chrome_extension/icon/atode-dev.svg
  When I compare it with atode.svg
  Then it has the same bookmark shape, a different background color, and a small corner mark
  And the bookmark has a contrast of at least 3:1 with the background
  And the 16 px render is clear next to the default icon
```

Proof: script test for the shape and the contrast. A person looks at the
16 px render.

```gherkin
Scenario: GH131-AC2 Render both icon sets
  Given the two SVG files
  When I run mise run icons:build
  Then it renders 16, 32, 48 and 128 px PNGs from each SVG
  And it writes the SHA-256 of each SVG next to that SVG
  And a script test fails when an SVG changes without a new render
```

Proof: script test.

```gherkin
Scenario: GH131-AC3 Give each local build the dev identity
  Given web/ holds the default name, title and icons
  When I run mise run extension:build or mise run extension:build:dev
  Then the manifest has the name "Atode Dev" and the title "Atode Dev"
  And the manifest keeps the key
  And icons/atode-<size>.png hold the bytes of the dev PNGs
  And the build check fails when one of these is not true
```

Proof: script test, and the check in each build.

```gherkin
Scenario: GH131-AC4 Give the Store ZIP the default identity
  Given a checked local build
  When I run mise run extension:store-zip
  Then the manifest has no key, the name "Atode" and the title "Atode"
  And icons/atode-<size>.png have the bytes of web/icons/atode-<size>.png
```

Proof: script test.

```gherkin
Scenario: GH131-AC4b Give the GitHub release ZIP the default identity
  Given a checked local build
  When I run mise run extension:zip
  Then the manifest has the key, the name "Atode" and the title "Atode"
  And icons/atode-<size>.png have the bytes of web/icons/atode-<size>.png
```

Proof: script test.

```gherkin
Scenario: GH131-AC5 Refuse a release ZIP with a dev identity
  Given a release ZIP with the dev name, the dev title or a dev icon
  When extension:store-verify checks the Store ZIP, or extension:zip checks the GitHub ZIP
  Then the check fails and names the field or the file
  And extension:zip leaves no GitHub ZIP
```

Proof: script test.

```gherkin
Scenario: GH131-AC6 Show Dev in the pages of a local build
  Given the manifest name is "Atode Dev"
  When the popup or the options page opens
  Then it shows "Dev" next to the Atode heading
  And with the manifest name "Atode" of a release ZIP it shows no "Dev" text
```

Proof: view test for each page.

```gherkin
Scenario: GH131-AC7 Keep the current checks
  Given the local build has the dev identity
  When I run the tests and the build checks
  Then M3-AC11, M6-AC4, GH36-AC7 and the #84 Store checks pass
  And two ZIPs of the same input have the same bytes
  And the two release ZIPs differ only in the manifest key
```

Proof: script test, `extension:build`, and `extension:store-zip`.

```gherkin
Scenario: GH131-AC8 See the two builds side by side
  Given the Store install and the local unpacked build in one Chrome profile
  When the owner looks at the toolbar, the extension menu and chrome://extensions
  Then the two are different in each place
```

Proof: a manual check by the owner.

## Limits

- `extension:store-verify` compares the icons with the current dev PNGs. It
  does not know a dev icon of an older render.
- `extension:store-verify` does not refuse the title "Save to Atode". The
  Store ZIPs of 0.14.1 and older have it, and a person must be able to check
  them again.
- An install of the GitHub release ZIP looks like the Store install. Only the
  ID tells them apart.
- The right-click item stays "Save to Atode" in each build.

## Out of scope

- A third ID or a new manifest `key`.
- Changes to `ATODE_EXTENSION_IDS`. The server allows both IDs.
- A new Store listing, new Store screenshots, or a Store upload.
