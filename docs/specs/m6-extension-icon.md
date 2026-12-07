# M6 spec: extension icon

Issue: [#8](https://github.com/NakamaDevs/atode/issues/8).
Release: `chrome-extension-v0.3.0`.

Atode has no icon, so Chrome shows a grey letter in the toolbar and a grey
puzzle piece next to "Save to Atode" in the context menu. M6 adds an original
icon, one SVG source, and PNGs generated from it.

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

**M6-AC1.** Given the repository, then
`apps/chrome_extension/icon/atode.svg` is the only icon source. It has a
`0 0 128 128` view box, and only `rect` and `path` shapes with solid fills. It
has no text, no embedded image, no gradient, and no script. Proof: script
test.

**M6-AC2.** Given the SVG, when `mise run icons:build` runs, then
`scripts/icons.sh` renders `apps/chrome_extension/web/icons/atode-16.png`,
`-32`, `-48`, and `-128` with resvg 0.50.0, and writes the SHA-256 of the SVG
to `apps/chrome_extension/icon/atode.svg.sha256`. The script is POSIX `sh` and
passes ShellCheck. resvg is pinned in `mise.toml`, and `mise.lock` holds its
checksums for linux-x64 and macos-arm64. Proof: `mise run lint:shell` in
`verify`, and M6-AC3.

**M6-AC3.** Given the committed PNGs, then each one is an RGBA PNG with the
width and height in its name, and the recorded SHA-256 matches the SVG. So an
SVG change without a new render fails `verify`. A hand edit of a PNG is not
detected. Proof: script test.

## Manifest and build

**M6-AC4.** Given the build, then `manifest.json` has `icons` and
`action.default_icon`, and each names exactly the sizes 16, 32, 48, and 128,
mapped to `icons/atode-<size>.png`. The build check fails when a named icon
is missing, is not a PNG, or has other dimensions. The zip holds the icons.
The version is `0.3.0`, and the zip is
`build/atode-chrome-extension-0.3.0.zip`. M6 replaces the M5-AC8 version and
zip name. Proof: `extension_build.py` tests, the extension's
manifest unit test, and E2E.

**M6-AC5.** Given the SVG colors, then the ribbon against the tile and the
tile against a light toolbar (`#FFFFFF`) have a WCAG contrast ratio of at
least 4.5:1. Against Chrome's dark toolbar (`#35363A`), the tile has at least
2:1, and the white ribbon at least 10:1, so the ribbon carries the shape
there. Proof: script test, and the screenshots of M6-AC7.

## In Chrome

**M6-AC6.** Given Chrome with the built extension, when the E2E loads each
icon from the extension, then each one loads as an image with the width and
height of its size. Proof: E2E.

**M6-AC7.** Given macOS and agent-desktop v1.3.1, when the M3 acceptance
script runs, then it also saves a screenshot of the Atode icon in the toolbar
and of the context menu with "Save to Atode", and the evidence holds both.
Proof: `mise run acceptance:desktop`, and the screenshots, which a person
looks at. A script cannot judge if the icon looks right.

## Out of scope

A Chrome Web Store listing and its promo images, a separate icon for dark
mode (`theme_icons` is Firefox only), and an icon in the popup or the options
page.
