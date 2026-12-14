# GH-65 spec: one shadcn look for the web app, the admin site, and the extension

Issue: [#65](https://github.com/NakamaDevs/atode/issues/65).
Milestone: Web app v1. Components: web, admin, chrome-extension, and server
(the server serves the web app, the admin site, and the sign-in pages).

All facts were read on 2026-12-14.

## Goal

The web app, the admin site, and the pages of the Chrome extension look
like the Flutter apps of [#60](gh-60-shad-ui.md): shadcn/ui, zinc with the
cyan accent, radius 5.8 px, Inter, and the `luma` style, in light and
dark. The dark theme follows the system setting. The pages do the same
things as before, and they load nothing from a third party.

The owner asked on 2026-12-14: "native shadcn where it's usable, and the
Jaspr version".

## The theme

The values come from the NakamaDevs fork of shad, commit
`f122003f3a4a4056f5cda2141f2eafbeb932c5b0`, the same theme as #60:

| Token | Light | Dark | Source |
|---|---|---|---|
| `--background` | `#ffffff` | `#09090b` | `ShadZincColorScheme` |
| `--foreground` | `#09090b` | `#fafafa` | zinc |
| `--card` | `#ffffff` | `#18181b` | zinc |
| `--primary` | `#007595` | `#005f78` | `ShadAccentScheme.cyanLight`, `cyanDark` |
| `--primary-foreground` | `#ecfeff` | `#ecfeff` | cyan |
| `--secondary`, `--muted`, `--accent` | `#f4f4f5` | `#27272a` | zinc |
| `--secondary-foreground`, `--accent-foreground` | `#18181b` | `#fafafa` | zinc |
| `--muted-foreground` | `#71717b` | `#9f9fa9` | zinc |
| `--destructive` | `#e7000b` | `#ff6467` | zinc |
| `--border` | `#e4e4e7` | `rgb(255 255 255 / 10%)` | zinc |
| `--input` | `#e4e4e7` | `rgb(255 255 255 / 15%)` | zinc |
| `--ring` | `#9f9fa9` | `#71717b` | zinc |
| `--radius` | `5.8px` | `5.8px` | the owner's theme |

The radius scale is that of shad: `sm` 0.75, `lg` 1.25, `xl` 1.75, `2xl`
2, `3xl` 3, and `4xl` 4 times `--radius`. The `luma` style of shad sets
these parts:

- Buttons and cards: `4xl`, so a button is a pill.
- Fields: no border, filled with `--input` at 50 %. A text area: `2xl`.
- Alerts: `2xl`, list items `2xl`.
- Card border at 5 % (light) and 10 % (dark) opacity, with the `md` shadow.
- Focus ring: `--ring` at 30 %.

## Options

### Option 1: `shadcn_jaspr` 0.4.3

The owner's fork `NakamaDevs/shadcn_jaspr` holds it at commit
`255e7536a94f44f17e0197bf76b648e75bcca9dc` (MIT, released 2026-03-23).
The genkan site uses it.

- **Jaspr.** Its pubspec asks for `jaspr: ^0.22.0`. Atode pins Jaspr
  0.23.5, and `^0.22.0` does not include 0.23. So it resolves only with a
  `dependency_overrides` entry for `jaspr`. Genkan does this, and its tests
  show that the components render with 0.23.5.
- **Tailwind.** The components are Tailwind classes. The build needs the
  Tailwind CSS standalone CLI. Genkan pins `tailwindlabs/tailwindcss`
  4.3.5 (2026-11-06, older than 7 days) through mise: an 80 MB binary for
  each platform, with two checksums in `mise.lock`. The theme file of the
  package also imports `tw-animate-css`, an npm package. Genkan drops it.
- **Build.** Each of the three apps gets a CSS step before `dart compile
  js`, which must name every Dart source that holds a class. The server's
  sign-in pages are Dart strings, not Jaspr components, so they get no
  component and need their own CSS anyway.
- **Change.** Every view moves to the package components. That changes the
  markup, the test selectors, and the risk to behavior in three apps.
- **Supply chain.** One Git dependency, one override, and one binary tool.

### Option 2: native shadcn CSS (chosen)

One stylesheet, `packages/atode_web_theme/atode.css`, holds the shadcn/ui
variables of the theme above, the dark values in
`@media (prefers-color-scheme: dark)`, the Inter faces, and the component
styles of shadcn/ui for the elements that the pages use: button (default,
outline, destructive), input, card, alert, table, badge, and list rows.
The web app, the admin site, the extension pages, and the sign-in pages
all use it. Each keeps a short layout sheet of its own, which uses only the
variables.

- No new dependency, no new tool, and no change to the build steps except
  a copy.
- The markup stays as it is. The current classes (`.button.primary`,
  `.notice`, `.actions`, and others) get the shadcn styles, so the tests
  and E2E keep their selectors.
- The same file styles the server's sign-in pages.

### The choice

**Option 2.** It is not close:

1. It needs no new dependency. Option 1 needs a Git dependency, a version
   override, and an 80 MB build tool on each machine and runner.
2. It covers all four surfaces with one file. Option 1 does not cover the
   sign-in pages.
3. It keeps the markup, so the behavior and the tests do not change.

The cost is that we keep the component styles ourselves. They are small,
because the pages use few components. If a later issue needs dialogs,
menus, or popovers, the choice can be checked again.

## Fonts

- The pages use Inter from `packages/atode_theme/fonts/`, the files that
  #60 ships: Regular (400), Medium (500), and SemiBold (600). No new font
  file enters the repository.
- Each build copies the three files and `OFL.txt` to `fonts/` next to
  `atode.css`. `@font-face` uses a relative URL and `font-display: swap`.
- The pages use no weight above 600, so the other #60 files are not
  copied.
- The three files are 975 KB. The server sends `Cache-Control: no-cache`
  with no validator today, so each page load would download them again.
  The server adds a strong `ETag` (SHA-256 of the bytes) to each static
  file and answers `304` to a matching `If-None-Match`. So a second load
  costs only the requests. This also helps `main.dart.js`.

## Server changes

- The CSP of the web app, the admin site, and the sign-in pages adds
  `font-src 'self'`. `default-src 'none'` blocks fonts today. All other
  parts stay the same, and `connect-src` stays `'self'`.
- The static file types add `ttf` as `font/ttf`.
- The sign-in pages link `/atode.css` from the web app files before
  `/oauth/page.css`. Without the web app files they keep their own layout
  and the system font.

## Scope and non-goals

In scope: the shared stylesheet, the four surfaces, the build copies, the
server changes above, the screenshots, and the releases.

Non-goals:

- New components or new behavior. A dark-mode switch (the system setting
  decides, as in #60).
- `shadcn_jaspr` and Tailwind (see the choice).
- The Flutter apps (#60) and the Alfred workflow.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

```gherkin
Scenario: GH65-AC1 Hold the Atode theme in one stylesheet
  Given packages/atode_web_theme/atode.css
  When a test reads its custom properties
  Then the light values and the dark values equal the table of this spec
  And the radius is 5.8px
  And the dark values apply under prefers-color-scheme: dark
```

Proof: unit (`scripts/test_web_theme.py`).

```gherkin
Scenario: GH65-AC2 Bundle Inter and load nothing from another host
  Given the builds of the web app, the admin site, and the extension
  When a test reads each build output
  Then fonts/ holds Inter-Regular.ttf, Inter-Medium.ttf, Inter-SemiBold.ttf, and OFL.txt
  And each font file has the bytes of the file in packages/atode_theme/fonts
  And no HTML or CSS file of the output names an http or https URL
```

Proof: unit, in the build tests of each app.

```gherkin
Scenario: GH65-AC3 Use the shared stylesheet on every surface
  Given the pages of the web app, the admin site, the extension popup, and the extension options page
  When a test reads each HTML file
  Then each links atode.css before its own stylesheet
  And no stylesheet of an app holds a color value that is not a theme variable
```

Proof: unit.

```gherkin
Scenario: GH65-AC4 Allow bundled fonts and keep the rest of the policy
  Given the server serves the web app or the admin site
  When a client gets a page or a font
  Then the CSP is the old policy with font-src 'self' added
  And connect-src is still 'self' in production
  And a .ttf file answers with Content-Type: font/ttf
```

Proof: integration, and `mise run smoke` on the deployed server.

```gherkin
Scenario: GH65-AC5 Let the browser keep static files
  Given a static file of the web app or the admin site
  When a client gets it and then asks again with If-None-Match and the ETag of the first answer
  Then the first answer has a strong ETag from the SHA-256 of the bytes
  And the second answer is 304 with no body
  And a different If-None-Match gets 200 and the file
```

Proof: integration.

```gherkin
Scenario: GH65-AC6 Style the sign-in pages with the theme
  Given the server has the web app files
  When the browser opens a sign-in page of the hand-off
  Then the page links /atode.css before /oauth/page.css
  And /oauth/page.css uses only the theme variables
```

Proof: integration.

```gherkin
Scenario: GH65-AC7 Keep the extension permissions
  Given the built extension
  When a test reads manifest.json
  Then the permissions and host permissions are the same as in chrome-extension-v0.9.0
  And the zip holds the fonts and atode.css
```

Proof: unit (`scripts/test_extension_build.py`).

```gherkin
Scenario: GH65-AC8 Keep the behavior
  Given the new stylesheets
  When the unit tests, the local E2E, and the deployed E2E run
  Then they pass with no change to a selector or a test step
```

Proof: `mise run verify`, `mise run e2e`, and `mise run e2e:deployed`.

```gherkin
Scenario: GH65-AC9 Show each surface before and after
  Given the local stack with synthetic data
  When the capture runs on main before the change and on the change
  Then the evidence has each screen of the web app, the admin site, the extension popup, the extension options page, and the sign-in page
  And each screen is there before and after, in light and in dark
```

Proof: `mise run screenshots`, headless, with the images in the release
evidence and in `docs/screenshots/`.

```gherkin
Scenario: GH65-AC10 Ship the look
  Given the change is on main
  When the deploy, the smoke check, and the deployed E2E pass
  Then releases of web, admin, chrome-extension, and server are out with the evidence
```

Proof: the release workflow runs and the evidence folders.

## Validation plan

1. The before images: extend the capture with the admin site, the sign-in
   page, and dark images of the extension, then run it on main.
2. Tests first for AC1 to AC7, each failing before the change.
3. The stylesheet and the layout sheets, then the server changes.
4. `mise run verify`, `mise run e2e`, and the after images.
5. Locked push, deploy, `mise run smoke`, `mise run e2e:deployed`.
6. Releases at the next free versions: web 0.4.0, admin 0.2.0,
   chrome-extension 0.10.0, and server 0.11.0.

Not automatic: the look itself. A person reads the images.

## Risks

- **Our own component styles.** They can drift from shadcn/ui. The table
  of AC1 fixes the colors, and the images show the rest.
- **Font size of the extension.** The zip grows by about 1 MB.
- **The sign-in pages without the web app.** A server with no web app
  files shows them with the system font and no theme. The deployed server
  always has the files.
