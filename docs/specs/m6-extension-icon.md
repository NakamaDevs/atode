# M6 spec: extension icon

Issue: [#8](https://github.com/NakamaDevs/atode/issues/8).
Release: `chrome-extension-v0.3.0`.

Atode has no icon, so Chrome shows a grey letter in the toolbar and a grey
puzzle piece next to "Save to Atode" in the context menu. M6 adds an original
icon, one SVG source, and PNGs generated from it.

Since #131, a local build has a second icon, `atode-dev.svg`, at the same
paths. See [gh-131-dev-extension-icon.md](gh-131-dev-extension-icon.md).

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. The local E2E (`mise run e2e`) and the agent-desktop
v1.3.1 acceptance (`mise run acceptance:desktop`) run locally only, not in
`verify` or CI.

## The design

A white bookmark ribbon with a V notch at the bottom, on a teal (`#0E7F76`)
rounded square. There are no letters, no gradients, and no shadows, so it
reads at 16 px. The straight edges of the ribbon and the tile sit on the
16 px grid (8 units of the 128-unit canvas), so they render sharp at 16 px.
The notch tip (y=84), its two diagonals, and the round corners are smoothed. The design is original. It does
not copy the icon or style of any other product.

## Source and generation

```gherkin
Scenario: M6-AC1 Use a single icon source
  Given the extension source is available
  When I inspect the icon artwork
  Then apps/chrome_extension/icon/atode.svg is the only source
  And its view box is "0 0 128 128" and it uses only rect and path shapes with solid fills
  And it has no text, embedded image, gradient or script
```

Proof: script test.

```gherkin
Scenario: M6-AC2 Render the icon set reproducibly
  Given mise.toml pins resvg 0.50.0
  And mise.lock holds the linux-x64 and macos-arm64 checksums
  When I run mise run icons:build
  Then scripts/icons.sh renders apps/chrome_extension/web/icons/atode-16.png
  And it also renders the -32, -48 and -128 variants
  And it writes the SVG SHA-256 to apps/chrome_extension/icon/atode.svg.sha256
  And the script uses POSIX sh and passes ShellCheck
```

Proof: `mise run lint:shell` in `verify`, and M6-AC3.

```gherkin
Scenario: M6-AC3 Check the committed icons
  Given the repository contains rendered icons
  When I run verify
  Then each file must be an RGBA PNG with the width and height in its name
  And the recorded SHA-256 must match the SVG
  And a source change without a new render fails verification
```

The check cannot detect a manual edit to a PNG.

Proof: script test.

## Manifest and build

```gherkin
Scenario: M6-AC4 Package the M6 icons
  Given the extension build has version 0.3.0
  When I check manifest.json and the release archive
  Then icons and action.default_icon each map exactly 16, 32, 48 and 128 to icons/atode-<size>.png
  And a missing icon, a non-PNG file or incorrect dimensions fail the build check
  And build/atode-chrome-extension-0.3.0.zip contains the icons
```

M6 replaces the M5-AC8 version and zip name.

Proof: `extension_build.py` tests, the extension's
manifest unit test, and E2E.

```gherkin
Scenario: M6-AC5 Maintain icon contrast on both toolbars
  Given the SVG defines the tile and ribbon colors
  When I measure WCAG contrast
  Then ribbon against tile and tile against #FFFFFF each reach at least 4.5:1
  And against Chrome's dark toolbar #35363A the tile reaches at least 2:1
  And the white ribbon reaches at least 10:1 against that toolbar
```

Proof: script test, and the screenshots of M6-AC7.

## In Chrome

```gherkin
Scenario: M6-AC6 Load each icon in Chrome
  Given Chrome has the built extension
  When the E2E test loads each icon from the extension
  Then each loads as an image with the expected width and height
```

Proof: E2E.

```gherkin
Scenario: M6-AC7 Capture the icon on macOS
  Given agent-desktop v1.3.1 runs on macOS
  When I run the M3 acceptance script
  Then the evidence shows both the Atode toolbar icon and the "Save to Atode" context menu in screenshots
```

Proof: `mise run acceptance:desktop`, and the screenshots, which a person
looks at. A script cannot judge if the icon looks right.

## Out of scope

A Chrome Web Store listing and its promo images, a separate icon for dark
mode (`theme_icons` is Firefox only), and an icon in the popup or the options
page.
