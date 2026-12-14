# GH-66 spec: README and gallery screenshots of the new look

Issue: [#66](https://github.com/NakamaDevs/atode/issues/66).
Milestone: `Tooling and setup`. It changes no component, so it has no
release.

Status: done. The gallery was made on 2026-12-14 from commit `2215d4b`.

All facts were read on 2026-12-14.

## Goal

The README and the gallery in `docs/screenshots/` show each surface of
Atode with the new look: the Chrome extension, the web app, the admin
site, the desktop app, and the mobile app. Each image comes from a
released version, and the text names the versions.

The released versions are Chrome extension 0.10.0, web app 0.4.0, admin
app 0.2.0, server 0.11.0, desktop app 0.3.0, and mobile app 0.4.0.

## Decisions

### The desktop and mobile images come from widget tests

The gallery of #46 opens the browser surfaces in headless Chrome. The
desktop app and the mobile app are Flutter apps. A window or a device
would be necessary for an image of the real app, in each color scheme.

So two Flutter tests draw the screens of the apps to PNG files, as the
evidence tests of #60 do. They are in `e2e/capture/flutter/`, and they run
with the Flutter pin and the packages of each app:
`flutter test ../../e2e/capture/flutter/<file>` in the folder of the app.
They use the code of `apps/desktop/lib` and `apps/mobile/lib` as it is, and
they change no file of an app. So no component changes, and the images
show the released code.

These images have no window frame, no status bar, and no keyboard. The
desktop images use the macOS platform. The mobile app has the same screens
on iOS and on Android, so the gallery has one set for the two.

Each test writes the text of each image next to it. The text is each text
on the screen and the text of each field that is not a password field.

### Data

The data is synthetic, as in #46. The links are on `example.com`,
`example.org`, and `example.net`. The test server of the desktop tests is
`https://atode.example/`. The text check accepts the top-level domain
`.example`, which RFC 2606 reserves, as it accepts the three example
domains. The settings image of the desktop app shows the path of the
bundled binary, which holds `Atode.app`. The list allows that one name for
that image.

### One command

`mise run screenshots` runs the two Flutter tests first. Then the capture
of #46 takes their files, checks their text, and writes the gallery page
and `visible-text.txt`. The "Made from" block names six versions.

The block names released versions. The version of a component is its
newest release tag. A pubspec can hold a newer version that is not
released yet. So the capture compares the files that draw the screens of
each component with that tag, and it stops when they differ.

The capture stops when the checkout has local changes. Then the commit in
the "Made from" block is the commit that made the images.

### The README

The README shows eight images: each of the five surfaces, with a light and
a dark image for the popup, the desktop app, and the mobile app. Its text
names the six versions. The note that the screens are plain goes.

## Acceptance criteria

```gherkin
Scenario: GH66-AC1 List the desktop and mobile images
  Given the screenshot list
  When the gallery tests run
  Then the list has a surface for the desktop app, 1200 pixels wide
  And the list has a surface for the mobile app, 390 pixels wide
  And each of the two surfaces has light and dark images
```

```gherkin
Scenario: GH66-AC2 Show each surface in light and dark
  Given the screenshot list
  When the gallery tests run
  Then each surface has an image in the light and in the dark color scheme
```

```gherkin
Scenario: GH66-AC3 Check the text of the Flutter images
  Given a Flutter test wrote an image and its text
  When the capture takes the image
  Then it refuses text that the check of GH46-AC4 refuses
  And visible-text.txt has the text of the image
```

```gherkin
Scenario: GH66-AC4 Accept the reserved example top-level domain
  Given a text with a host under .example
  When the text check reads it
  Then the host is a placeholder
  And a host that only ends in the letters "example" is not a placeholder
```

```gherkin
Scenario: GH66-AC5 Name the six versions
  Given the gallery page names six versions in its "Made from" block
  When readme:overview writes the screenshots block
  Then the block names the Chrome extension, the web app, the admin app, the server, the desktop app, and the mobile app with their versions
  And a gallery page that lacks one of them is an error
```

```gherkin
Scenario: GH66-AC6 Show every surface in the README
  Given the README
  When the tests read it
  Then it shows an image of each of the five surfaces
  And it shows a dark image
  And it does not say that the screens are plain
```

```gherkin
Scenario: GH66-AC7 Make the images from a clean checkout
  Given the checkout has a local change
  When mise run screenshots starts
  Then it stops before it makes an image
```

```gherkin
Scenario: GH66-AC8 Name released versions only
  Given a component whose pubspec has a version that is not released yet
  When the capture writes the "Made from" block
  Then the block names the newest release tag of the component
  And the capture stops if the files that draw its screens differ from that tag
```

## Validation plan

- `mise run verify` runs the gallery tests and the README tests.
- `mise run screenshots` on the commit of the releases makes each image.
- A person reads each image before the commit.

## Risks

- The Flutter images are not images of a window or a device. The release
  evidence of `desktop-v0.3.0` and `mobile-v0.4.0` has images of the real
  apps.
