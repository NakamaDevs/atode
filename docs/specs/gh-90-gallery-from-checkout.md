# GH-90 spec: the screenshot gallery shows the checkout it runs on

Issue: [#90](https://github.com/NakamaDevs/atode/issues/90).
Replaces GH66-AC8 of [gh-66-new-look-screenshots.md](gh-66-new-look-screenshots.md).

## Goal

`mise run screenshots` stopped when the screens of one of six components
differed from its newest release tag (GH66-AC8). Many sessions push to
`main`, and a release of each component can wait for hours, for example
while the GoodLinks import of #41 runs. So the gallery could not be made
again. The gallery now shows the checkout that it runs on, and it records
what that is: the commit, and the version and release state of each
component.

## Decisions

1. **The checkout.** The capture draws each screen from the checkout, as
   before. It no longer stops when the screens of a component differ from
   a release.
2. **A clean checkout.** The capture still stops when the checkout has
   local changes, so the commit in the "Made from" block is the commit
   that made the images.
3. **The "Made from" block** names the date and the commit, then one line
   for each of the six components, in the same order as before:
   `- <name> <version>, <state>`. `<version>` is the version in the
   pubspec of the component. `<state>` is one of:
   - `released`: the tag `<prefix><version>` exists, and the files that
     draw the screens are the same as at that tag;
   - `with changes after the release`: the tag exists, and those files
     differ from it;
   - `not released yet`: no tag of that version exists.
   The Chrome and Flutter lines do not change.
4. **An error stays an error.** A pubspec version that is older than the
   newest release tag of the component stops the capture, as before. It
   shows a checkout that is not on `main`.
5. **The README.** `scripts/readme_overview.py` reads the version and the
   state of each component. A `released` version shows as the version. Any
   other state shows as the version with the state in parentheses, for
   example `0.15.0 (with changes after the release)`.

## Acceptance criteria

```gherkin
Scenario: GH90-AC1 Screens with changes after the release do not stop the capture
  Given a component whose release tag of its pubspec version exists
  And the files that draw its screens differ from that tag
  When the capture writes the "Made from" block
  Then the line of the component is "- <name> <version>, with changes after the release"
```

```gherkin
Scenario: GH90-AC2 A released component says so
  Given a component whose release tag of its pubspec version exists
  And the files that draw its screens are the same as at that tag
  When the capture writes the "Made from" block
  Then the line of the component is "- <name> <version>, released"
```

```gherkin
Scenario: GH90-AC3 A version with no tag is not released yet
  Given a component whose pubspec version has no release tag
  When the capture writes the "Made from" block
  Then the line of the component is "- <name> <version>, not released yet"
```

```gherkin
Scenario: GH90-AC4 An older pubspec stops the capture
  Given a component whose pubspec version is older than its newest release tag
  When the capture writes the "Made from" block
  Then the capture stops and names the component, the pubspec version, and the release
```

```gherkin
Scenario: GH90-AC5 The README names each version with its state
  Given a gallery page with a "Made from" block of six component lines
  When scripts/readme_overview.py writes the screenshots block
  Then a released version shows as the version
  And any other version shows as the version with its state in parentheses
```

## Tests

- `e2e/test/released_version_test.dart`: GH90-AC1 to AC4, with a fake
  `git`.
- `scripts/test_readme_overview.py`: GH90-AC5.
- `mise run screenshots` on a clean checkout of `main`, then a person
  reads each image before the commit.
