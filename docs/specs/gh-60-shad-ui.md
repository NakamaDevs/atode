# GH-60 spec: the desktop and mobile UI with shad and the Atode theme

Issue: [#60](https://github.com/NakamaDevs/atode/issues/60).
Milestones: `Desktop app v1` and `Mobile app v1`. Releases:
`desktop-v0.2.0` first, then the next mobile version.

All facts were read on 2026-12-14.

Status: done. The desktop part is released as
[desktop-v0.2.0](https://github.com/NakamaDevs/atode/releases/tag/desktop-v0.2.0)
(GH60-AC1 to AC11), and the mobile part as
[mobile-v0.4.0](https://github.com/NakamaDevs/atode/releases/tag/mobile-v0.4.0)
(GH60-AC12 to AC17).

## Goal

The desktop app and the mobile app draw their screens with
[shad](https://github.com/serverpod/shad) and one Atode theme. The apps do
the same things as before. They never get a font from the network.

## The theme

The owner gave the light theme (2026-12-14):

```dart
ShadThemeData(
  brightness: Brightness.light,
  colorScheme: const ShadZincColorScheme.light().applyAccentScheme(
    ShadAccentScheme.cyanLight,
  ),
  radius: BorderRadius.circular(5.8),
  textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
  style: ShadStyleTokens.luma,
)
```

The dark theme has the same radius, text theme, and style, with
`Brightness.dark` and
`const ShadZincColorScheme.dark().applyAccentScheme(ShadAccentScheme.cyanDark)`.
The app uses the light or the dark theme as the system setting says.

## Scope and order

1. The shared theme package and the desktop app (this part, release
   `desktop-v0.2.0`).
2. The mobile app, after #19 and #20 are on `main`, in a second worktree.
   Until then, this work does not change `apps/mobile`.

Not in scope: new screens, new functions, a theme switch in the settings,
and a change to the web app, the admin app, or the extension.

## Decisions

### One theme package

The theme is in `packages/atode_theme`, a Flutter package that both apps
use by path. It holds the two themes, the Inter files, the license of
Inter, and the function that turns off font downloads. It is not a member
of the pub workspace, for the same reason as the apps: `verify` and CI
have no Flutter. It has its own `pubspec.lock`, and
`scripts/theme-check.sh` checks it. `scripts/desktop-check.sh` runs that
script first, so `mise run desktop:check` and the desktop release job
check the theme too.

### shad comes from the NakamaDevs fork

`shad` is a Git dependency on `https://github.com/NakamaDevs/shad.git` at
commit `f122003f3a4a4056f5cda2141f2eafbeb932c5b0`. That commit is version
1.0.2 of upstream `serverpod/shad`. Its `lib/` and `pubspec.yaml` are the
same as the pub.dev archive `shad-1.0.2.tar.gz` (SHA-256
`f99604bb239b14ba5b0815161df444e1a54fac1fa6e8cf2d6c63919c30c848dc`,
published 2026-10-30). The fork is public, and
`~/Developer/nakamadevs/shad` is a local clone. The license is MIT.

Reason: the owner asked on 2026-12-14 to use the NakamaDevs forks of
`shad` and `shadcn_jaspr`, so that a deleted upstream repository does not
stop a build. A full commit SHA is a stronger pin than a version. To go
back to pub.dev, replace the `git:` block with `shad: 1.0.2`.

### Other new versions

Every new version is at least 7 days old on 2026-12-14.

| Package | Version | Published | Note |
|---|---|---|---|
| `google_fonts` | 9.0.0 | 2026-09-28 | direct |
| `slang` | 4.19.3 | 2026-12-01 | override: 4.19.4 is from 2026-12-12 |
| `two_dimensional_scrollables` | 0.5.7 | 2026-12-01 | override: 0.5.8 is from 2026-12-11 |
| `lucide_icons_flutter` | 4.0.5 | 2026-11-27 | the icons of shad |
| `path_provider` | 2.1.6 | 2026-06-15 | `google_fonts` needs it |
| `path_provider_android` | 2.2.23 | 2026-03-25 | override: 2.3.0 and later need the `jni` plugin |

`scripts/theme-check.sh` resolves with `--enforce-lockfile`. The lock files
give the other versions and their hashes.

`google_fonts` brings `path_provider`, the first plugin of the desktop
app. `google_fonts` calls it only to look for a font that an earlier
download kept, and the apps download none. The #30 decision "no plugin"
was about token storage, and that part does not change.

`path_provider_android` 2.3.0 and later need the `jni` plugin. `jni` is
also a Linux plugin, so it would add native code to the Linux desktop
build. Version 2.2.23 uses a platform channel, and it keeps `jni` out of
each build. On macOS, `path_provider_foundation` 2.6.0 uses `objective_c`
with a build hook.

### Inter is in the package, and no font comes from the network

- `packages/atode_theme/fonts/` holds six static Inter files: Regular,
  Medium, SemiBold, Bold, ExtraBold, and Italic. These are the weights
  that shad 1.0.2 uses. Each file is the file that `google_fonts` 9.0.0
  names for that variant, with the same SHA-256
  (`https://fonts.gstatic.com/s/a/<sha256>.ttf`, read one time on
  2026-12-14).
- `google_fonts` finds a font in the assets by its file name before it
  tries the network. `useBundledFonts()` sets
  `GoogleFonts.config.allowRuntimeFetching = false` and gives
  `google_fonts` an HTTP client that refuses every request. Each app calls
  it before `runApp`.
- A text style with a weight that is not in the package would fall back to
  the system font. The tests fail when `google_fonts` reports a font that
  it could not load.
- `fonts/OFL.txt` is the SIL Open Font License 1.1 of Inter, from
  `google/fonts` at commit `97b86ff6f36da243cc5de16185f9e82eebec2970`
  (`ofl/inter/OFL.txt`). It is an asset of the package, so it is in each
  app bundle. `useBundledFonts()` also adds it to Flutter's
  `LicenseRegistry`.

### The desktop screens

`apps/desktop/lib` uses `package:shad/shad.dart` and no Material import.
`ShadApp` replaces `MaterialApp`. shad has no app bar and no list tile, so
the app has small widgets of its own for the title bar and the link row.
The icons are Lucide icons.

| Before (Material) | After (shad) |
|---|---|
| `MaterialApp`, `ThemeData` | `ShadApp` with `atodeLightTheme` and `atodeDarkTheme` |
| `TextField` | `ShadInput` |
| `FilledButton`, `OutlinedButton`, `TextButton` | `ShadButton`, `ShadButton.outline`, `ShadButton.ghost` |
| `IconButton` with `tooltip` | `ShadIconButton.ghost` in a `ShadTooltip`, with a key and a semantic label |
| `SegmentedButton` | `ShadTabs` (tab bar only) |
| `AlertDialog`, `showDialog` | `ShadDialog`, `showShadDialog` |
| `SwitchListTile` | `ShadSwitch` with a label and a second line |
| `CircularProgressIndicator`, `LinearProgressIndicator` | `ShadSpinner`, `ShadProgress` |
| `Divider`, `VerticalDivider` | `ShadSeparator` |
| `MaterialPageRoute` | `ShadPageRoute` |

Each text, key, and action stays. The tests found the icon buttons by
their Material tooltip. They now find them by key: `save-link`, `sync-now`,
`open-settings`, `mark-read`, `mark-unread`, `archive`, `copy-setup-line`,
and `settings-back`. The tooltip texts stay the same.

One thing changes. shad has no selectable text, so the title, the URL, and
the set-up line use the `SelectableRegion` of Flutter. A person selects
the text with the mouse and copies it with the keyboard, as before. The
Material menu with "Copy" on a right-click is not there.

### Screenshots

`apps/desktop/test/screenshots_test.dart` draws the five screens of the
#30 evidence and the save dialog in the light and the dark theme, with synthetic links on
`atode.example`, and writes PNG files when `ATODE_SHOTS` names a folder. It
runs in `flutter test`, so it opens no window. The "before" files come
from the same test on the Material app, at the commit before the change.

The macOS E2E (`mise run desktop:e2e`) opens the app window. It runs only
after the coordinator knows.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Theme package

```gherkin
Scenario: GH60-AC1 Pin the new dependencies
  Given packages/atode_theme and apps/desktop name shad and google_fonts
  When the check tasks resolve them with --enforce-lockfile
  Then shad is the NakamaDevs fork at commit f122003f3a4a4056f5cda2141f2eafbeb932c5b0
  And google_fonts is 9.0.0
  And no new version is younger than 7 days on 2026-12-14
```

Proof: task output, and the table above.

```gherkin
Scenario: GH60-AC2 Give the light theme of the owner
  Given the atode_theme package
  When an app reads atodeLightTheme
  Then it is light, with zinc light and the cyan light accent
  And its radius is 5.8, its style is luma, and its text is Inter from google_fonts
```

Proof: unit test.

```gherkin
Scenario: GH60-AC3 Give the matching dark theme
  Given the atode_theme package
  When an app reads atodeDarkTheme
  Then it is dark, with zinc dark and the cyan dark accent
  And its radius, style, and text theme are those of the light theme
```

Proof: unit test.

```gherkin
Scenario: GH60-AC4 Use Inter from the package
  Given useBundledFonts ran
  When a screen draws text in each weight of the theme
  Then google_fonts loads each Inter file from the assets and reports no font that it could not load
  And each bundled file has the SHA-256 that google_fonts 9.0.0 names
```

Proof: widget test and unit test.

```gherkin
Scenario: GH60-AC5 Send no request for a font
  Given useBundledFonts ran
  When a screen draws text, also in a weight that is not in the package
  Then runtime fetching is off
  And no HTTP request starts
```

Proof: widget test with an HTTP client that counts.

```gherkin
Scenario: GH60-AC6 Ship the license of Inter
  Given an app uses the atode_theme package
  When the app is built
  Then the bundle holds packages/atode_theme/fonts/OFL.txt
  And the license list of the app has an entry for Inter with that text
```

Proof: unit test, and a check of the built bundle in
`scripts/desktop-build.sh`.

### Desktop

```gherkin
Scenario: GH60-AC7 Follow the system brightness
  Given the desktop app is open
  When the system setting is light, and then dark
  Then the app shows atodeLightTheme, and then atodeDarkTheme
```

Proof: widget test.

```gherkin
Scenario: GH60-AC8 Draw the desktop screens with shad only
  Given the source of apps/desktop/lib
  When a test reads each file
  Then no file imports material_ui, cupertino_ui, or a Material library of Flutter
  And the app's root is ShadApp
```

Proof: unit test and widget test.

```gherkin
Scenario: GH60-AC9 Keep the behavior of the desktop app
  Given the widget tests of #30
  When they run against the shad screens, with the new keys for the icon buttons
  Then each one passes with the same checks
  And each icon button keeps its tooltip text as its semantic label
```

Proof: `mise run desktop:check`.

```gherkin
Scenario: GH60-AC10 Show the screens before and after
  Given synthetic links on atode.example
  When the screenshot test runs at the commit before the change and at the release commit
  Then evidence/desktop-v0.2.0 has each of the five screens before and after, light and dark
```

Proof: the PNG files.

```gherkin
Scenario: GH60-AC11 Pass the desktop E2E and the builds
  Given the shad screens
  When mise run desktop:e2e runs on macOS and the release job builds macOS and Linux
  Then GH30-AC15 passes with its checks unchanged
  And the packages are built and the Linux self-check passes
```

Proof: E2E output and the release job.

### Mobile (second part)

The mobile app has two screens: the saved links and the sync settings. The
release is `mobile-v0.4.0`.

The navigation of [#136](gh-133-global-navigation.md) replaces the button
"Sync settings" and the sync screen. Settings holds the sync now, and a row
also reads its state after the host.

Decisions for the mobile screens:

- Each key of the tests stays: `open-sync`, `links`, `link-row`, `status`,
  `saved-url`, `sign-out`, `server-url`, `token`, `save-sync`, and
  `sync-message`. The texts stay the same.
- The Maestro flows and the Android E2E find parts of the screen by their
  accessibility text. So the icon button reads "Sync settings", the back
  button reads "Back", and a row reads "<title>\n<host>" as one node.
- A shad input has its label above the field. A tap on the label "Server
  URL" or "Token" puts the cursor in its field, as a tap on the Material
  label did.
- shad has no pull-to-refresh. The list has its own: a pull down of 72
  logical pixels or more starts a sync, and a spinner shows while the sync
  runs. The list bounces at its top on Android too.
- One pull starts one sync. The sync starts when the pull reaches the
  limit, not when the finger leaves the screen.
- The page route of shad fades the sync screen in. It has no swipe from
  the left edge on iOS, so the sync screen has its own: a swipe of 60
  logical pixels from the left edge goes back. The screen does not follow
  the finger as the Material route did.
- The name of a field is its accessibility label, and the visible name is
  not a second node.
- `path_provider` is new in the app. Its Android part stays at 2.2.23, so
  the app gets no `jni` plugin.

```gherkin
Scenario: GH60-AC12 Draw the mobile screens with the Atode theme
  Given the system has a light or a dark setting
  When the mobile app starts
  Then its root is ShadApp with atodeLightTheme and atodeDarkTheme
  And the theme follows the system setting
  And no file of apps/mobile/lib imports a Material or Cupertino library
```

```gherkin
Scenario: GH60-AC13 Use the bundled Inter in the mobile app
  Given the app has called useBundledFonts
  When the two screens are drawn in a widget test
  Then each text is in Inter
  And google_fonts reports no font that it could not load
  And the test makes no HTTP client
```

```gherkin
Scenario: GH60-AC14 Ship the license of Inter in the mobile packages
  Given packages/atode_theme holds OFL.txt and the six Inter files
  When mobile:package builds the APK, or mobile:package:ios builds the app
  Then the build fails unless the package holds OFL.txt and the six Inter files
```

```gherkin
Scenario: GH60-AC15 Keep the behavior of the mobile app
  Given the mobile app draws its screens with shad
  When the tests of #18, #19, and #20 run
  Then each of them passes with the same keys and texts
  And the icon button has the label "Sync settings" with a tap action
  And the back button has the label "Back" with a tap action
  And a row is one node that reads the title, a line break, and the host
  And a tap on the label of a field puts the cursor in that field
  And a pull down on the list starts one sync
  And on iOS a swipe from the left edge closes the sync screen
  And Save and Sign out are off while a check runs
```

```gherkin
Scenario: GH60-AC16 Show the mobile screens before and after
  Given the screenshot test has synthetic links only
  When the screenshot test runs before and after the change
  Then four screens exist in the light and the dark theme for each
  And each file holds synthetic data only
```

```gherkin
Scenario: GH60-AC17 Pass the mobile E2E on the emulator and the simulator
  Given the release APK and the simulator build of the shad screens
  When mobile:e2e, mobile:e2e:ios, and mobile:e2e:sync (android and ios) run
  Then each of them passes with its checks and its Maestro flows unchanged
```

Proof: `mise run mobile:check`, the build scripts, the PNG files, the E2E
output, and the mobile release.

## End outputs

- `packages/atode_theme/` and `scripts/theme-check.sh`.
- `apps/desktop` on shad, version 0.2.0, with a `CHANGELOG.md` entry.
- `releases.toml`: the desktop component watches `packages/atode_theme`
  and `scripts/theme-check.sh`.
- `docs/desktop.md`: the font and the license.
- `evidence/desktop-v0.2.0/`: check output, E2E output, and the before and
  after screenshots.

## Validation plan

1. Theme tests fail first (AC2 to AC6), then the package.
2. The "before" screenshots from the Material app (AC10).
3. Desktop tests fail first with the new keys and the shad root (AC7 to
   AC9), then the screens.
4. `mise run desktop:check`, `mise run verify`, and a local macOS build
   with the bundle check (AC6).
5. `mise run desktop:e2e` on macOS (AC11), after the coordinator knows.
6. The release job for `desktop-v0.2.0` builds macOS and Linux.

Not automatic: a look at each screenshot, and the start of the released
app on a second computer.

## Risks

- `path_provider` adds native code to the macOS build only: the build
  hook of `objective_c`. Its Linux part is Dart code. The local macOS
  build passed. The Linux build is checked only in the release job.
- shad 1.0.2 is new (2026-10-30). The fork and the commit pin keep the
  build stable.
- A later text style in a weight that is not bundled shows in the system
  font. The AC4 test catches it only on a screen that a test draws.
