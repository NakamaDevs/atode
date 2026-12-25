# GH-46 spec: a screenshot gallery made by a script

Issue: [#46](https://github.com/NakamaDevs/atode/issues/46).
Release: none. No component ships from this change. The capture code is test
code in `e2e/`, and the gallery is documentation.

## Goal

A reader of the README sees what Atode looks like. `docs/screenshots/` holds
one PNG for each state of each UI surface that ships today: the Chrome
extension popup, the extension options page, and the web app. One command,
`mise run screenshots`, makes every image again from the current code. It
uses a local server and synthetic data only, so no image can show a real
link, account, token, or host.

## Scope and non-goals

In scope:

- A capture program in `e2e/capture/` that reuses `ExtensionHarness`,
  `AtodeServerHarness`, and `StubGitHub`.
- `scripts/screenshots.sh` and the `mise run screenshots` task.
- The images, `docs/screenshots/README.md`, and
  `docs/screenshots/visible-text.txt`.
- A "Screenshots" section in the root `README.md`.
- Tests in `verify` that keep the list, the images, and the gallery page in
  agreement, and that scan the recorded text.

Non-goals:

- The admin site (#13), the mobile app, the desktop app, and the Alfred
  workflow. Each adds its screens to the list when it ships.
- The options page states "signed out" and "signed in" with GitHub. They do
  not exist until #27 ships. Today the options page has the token form only.
- Images that are the same byte for byte in each run. The popup shows the
  time of the last sync, and the web app shows today's date for a new device.
- The Chrome toolbar and the popup frame. Headless Chrome cannot open the
  toolbar popup, so the popup is captured as a page with the popup's width,
  as the E2E scenarios open it.
- A run in `verify` or CI. The task needs Chrome and Docker, and it takes
  minutes. It runs on demand.
- Dark images of the extension. `popup.css` and `options.css` have fixed
  light colors. Only the web app follows `prefers-color-scheme`.

## The screens

`e2e/lib/screenshot_list.dart` is the one list. Each entry has a file name, a
surface, a viewport width, and one sentence that says what the image shows.

| File | Shows |
|---|---|
| `extension-popup-empty.png` | The popup after install: no links, and sync is off |
| `extension-popup-links.png` | The popup with links, one of them read, after a good sync |
| `extension-popup-sync-waits.png` | The popup after "too many requests" (429): the last links shown, and a save that waits |
| `extension-popup-account-full.png` | The popup when the account on the server is full |
| `extension-options-first-run.png` | The options page before setup |
| `extension-options-token-refused.png` | The options page after the server refused the token |
| `extension-options-connected.png` | The options page after a good connection |
| `web-signed-out-light.png`, `web-signed-out-dark.png` | The web app with no session |
| `web-not-invited-light.png` | The web app after a GitHub account that is not invited tried to sign in |
| `web-signed-in-light.png`, `web-signed-in-dark.png` | The signed-in web app with saved links |
| `web-add-device-light.png`, `web-add-device-dark.png` | The token of a new device, shown once, with the placeholder token |
| `web-revoke-confirm-light.png` | The confirmation before a device is revoked |
| `web-error-light.png` | The message for a device with no name |

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name
starts with the criterion ID.

```gherkin
Scenario: GH46-AC1 Match every listed screenshot to one PNG
  Given the gallery has a screenshot list
  When I compare it with the PNG files in docs/screenshots/
  Then every entry has a file and every file has an entry
  And a missing or extra file fails the test
```

Proof: unit, `e2e/test/screenshots_test.dart`.

```gherkin
Scenario: GH46-AC2 Render the gallery from the list
  Given the list pairs each image with a sentence
  When I compare its rendering with docs/screenshots/README.md
  Then everything except the "Made from" block matches exactly
  And the page shows each image with its sentence
```

Proof: unit.

```gherkin
Scenario: GH46-AC3 Check screenshot dimensions
  Given the device scale factor is 2
  When the checker reads the PNG headers
  Then the popup is 720 px wide for 360 CSS px
  And the options page is 1600 px wide for 800 CSS px
  And the web app is 2000 px wide for 1000 CSS px
  And the reader rejects a file that is not a PNG
```

Proof: unit.

```gherkin
Scenario: GH46-AC4 Accept only synthetic page text
  Given the capture has visible text
  When the checker scans it before capture
  Then it accepts synthetic text and treats any dot between letters as a host
  And it permits only example.com, example.org, example.net and names under them for hosts and URLs
  And it permits atode.nakamadevs.com only as the default server in extension-options-first-run.png
  And it recognizes the built-in chrome://extensions/shortcuts help address only on Options
  And it rejects IPv4 and IPv6 addresses, single-label network hosts and localhost
  And it rejects any atode_ token except the placeholder and strings of 32 or more token characters
```

Proof: unit.

```gherkin
Scenario: GH46-AC5 Keep visible text for every screenshot
  Given the gallery has a list of images
  When I read docs/screenshots/visible-text.txt
  Then each entry has one section and every section passes the AC4 text check
```

Proof: unit.

```gherkin
Scenario: GH46-AC6 Pass the release evidence scan
  Given visible-text.txt uses atode_<placeholder> for the placeholder token
  When scan_file in scripts/release.py checks that file and every PNG
  Then it finds nothing and needs no exception
```

Proof: unit, `scripts/test_screenshots.py`.

```gherkin
Scenario: GH46-AC7 Link the gallery from the README
  Given the screenshot list contains images
  When I read the README's "Screenshots" section
  Then it links to docs/screenshots/README.md and shows at least one listed image
```

Proof: unit.

```gherkin
Scenario: GH46-AC8 Keep capture on demand
  Given the repository defines tasks in mise.toml
  When I inspect screenshots and verify
  Then screenshots runs scripts/screenshots.sh and verify does not run screenshots
```

Proof: unit, `scripts/test_screenshots.py`.

```gherkin
Scenario: GH46-AC9 Build the gallery from local data
  Given the capture uses a local server with a new database
  When I run mise run screenshots
  Then it builds the extension and web app and starts Postgres
  And it checks visible page text against AC4 before writing each image
  And a failed check stops capture without writing that screen's image
  And a successful run writes all listed images, the gallery page and the text file
```

Proof: E2E, `mise run screenshots`, on demand.

```gherkin
Scenario: GH46-AC10 Keep capture off deployed servers
  Given the capture must use a new temporary Chrome profile
  When the task checks whether ATODE_E2E_SERVER_URL is set without reading its value
  Then a set variable causes an error before any browser starts
  And otherwise Chrome starts with the new temporary profile
```

Proof: E2E.

```gherkin
Scenario: GH46-AC11 Review the images before committing
  Given the capture produced the gallery
  When a person reads each PNG before the commit
  Then every image shows the state described by its sentence and contains no real data
```

Proof: manual.

## README overview (owner direction, 2026-12-09)

The owner widened the issue in
[a comment on #46](https://github.com/NakamaDevs/atode/issues/46). The README
becomes an overview, in this order:

1. A note that Atode is an early draft: "make it work, then make it look
   good". Then the screenshots, each with the version that it shows.
2. The architecture by level. The 3D map image and its link stay. Then one
   section for each level: `Overview`, `Chrome extension`, `Web app`, and
   `Atode server`. A level section has the Celesketch image of the level, a
   Mermaid flowchart with the name of each component and each connection,
   and one line for each component: what it is, and the file that holds it.
   The map viewer shows a name only on hover, so the flowchart is the
   annotation.
3. The stack: the language, the framework, and the exact version of each
   part, read from `mise.toml`, `pubspec.lock`, and the deploy files.

### Inputs

- `docs/architecture/celesketch-map.json`: the public Celesketch document of
  the [map](https://www.celesketch.com/p/e76zdv232fptivur7a2d2d6c61a6704e),
  revision 15, as the coordinator fetched it on 2026-12-09. It is not edited
  here. The map is the owner's to edit.
- `docs/architecture/components.toml`: written by hand. It holds the source
  and date of the map, the file and one sentence for each component, and the
  known gaps between the map and the code for each level.
- `docs/images/architecture/level-*.jpg`: the coordinator's captures of the
  three levels, each under 300 KB. Since #52 they show the label of every
  component: `scripts/celesketch-pin-labels.js` pinned the labels in the
  viewer. The first captures were `.png` files with no labels.

### The generator

`scripts/readme_overview.py` writes three blocks of `README.md`, each between
two marker comments: `screenshots`, `architecture`, and `stack`.
`mise run readme:overview` runs it. With `--check` it changes nothing and
fails when a block is not current.

### Acceptance criteria

```gherkin
Scenario: GH46-AC12 Show level connections
  Given the map has children and connections across a level
  When the generator draws that level
  Then one subgraph contains each child of the level
  And the diagram includes each external endpoint of a cross-level connection
  And every connection has its name and direction both has two arrowheads
```

Proof: unit, `scripts/test_readme_overview.py`.

```gherkin
Scenario: GH46-AC13 Show only connections between top-level components
  Given the map has internal and cross-component connections
  When the generator draws the overview
  Then it includes every top-level component
  And cross-component connections appear by name between their top-level components
  And connections inside one component do not appear
```

Proof: unit.

```gherkin
Scenario: GH46-AC14 Check map entries and files
  Given the map and components.toml describe the components
  When the generator validates them
  Then it fails for a missing entry, an entry without a map component or a missing file
```

Proof: unit.

```gherkin
Scenario: GH46-AC15 Read stack versions from source files
  Given the generator has the project configuration
  When it builds the stack block
  Then it reads the Dart SDK from mise.toml and Serverpod and Jaspr from pubspec.lock
  And it reads the manifest version and minimum Chrome from manifest.json
  And production Postgres comes from deploy/compose.yaml
  And local Postgres comes from scripts/server-db-up.sh
  And each row names its source file
  And an unreadable source causes an error instead of an empty cell
```

Proof: unit.

```gherkin
Scenario: GH46-AC16 Keep the generated README current
  Given the repository has a committed README.md
  When mise run verify runs the generator in check mode
  Then the check requires an exact match
  And a version change fails verification until mise run readme:overview updates the README
```

Proof: unit.

```gherkin
Scenario: GH46-AC17 Show the versions used for capture
  Given the gallery records a "Made from" block in docs/screenshots/README.md
  When the generator builds the screenshots block
  Then it shows the recorded extension, web app and server versions
  And each displayed image belongs to the gallery
```

Proof: unit.

```gherkin
Scenario: GH46-AC18 Keep the requested section order and image size
  Given the owner specified the README section order
  When I check the README and its level images
  Then the sections follow that order and each level image exists and is under 300 KB
```

Proof: unit.

Not in scope: a change to the map. The gaps that the coordinator found are
text under the flowcharts. Flutter is not in the repository today, and the stack block says so. The
Aspire CLI and Node show as tools of the local development stack when
`mise.toml` pins them (#35).

## End outputs

- `docs/screenshots/*.png`, `docs/screenshots/README.md`, and
  `docs/screenshots/visible-text.txt`.
- `e2e/lib/screenshot_list.dart`, `e2e/lib/screenshot_text.dart`,
  `e2e/lib/too_many_proxy.dart`, `e2e/capture/screenshots_test.dart`,
  `e2e/test/screenshots_test.dart`.
- `scripts/screenshots.sh`, `scripts/test_screenshots.py`, and the
  `screenshots` task in `mise.toml`.
- The README section and a line in `e2e/README.md`.
- `scripts/readme_overview.py`, `scripts/test_readme_overview.py`, the
  `readme:overview` task, `docs/architecture/`, and
  `docs/images/architecture/`.
- No release tag. No changelog line: no file under a component's `watch`
  path changes. The closing comment on #46 says where the gallery is.

## Validation plan

1. Write `e2e/test/screenshots_test.dart` and `scripts/test_screenshots.py`
   first. They fail: there is no list, no image, and no task.
2. Write the list, the text check, and the PNG header reader. AC3 and AC4
   pass. AC1, AC2, AC5 still fail, because there are no images.
3. Write the capture and run `mise run screenshots`. AC1, AC2, AC5, AC6 pass.
4. Read each PNG (AC11).
5. `mise run verify`.

Not verified automatically: the pixels of an image. A program cannot say
that an image shows no private data. The text check reads the DOM text of the
page at capture time, which is the source of the pixels, and a person reads
each image.

## Design notes

### Synthetic data

- The stub GitHub signs in the account `demo` (id 1). The server gets
  `ATODE_OWNER_GITHUB_LOGIN=demo`.
- Links are on `example.com`, `example.org`, and `example.net`
  ([RFC 2606](https://www.rfc-editor.org/rfc/rfc2606#section-3) reserves
  them), with invented titles. The capture saves them in the extension
  through the worker hook `atodeSaveTab`, with a URL and a title as
  arguments, so no page is opened. It saves more through the server client.
- Devices have invented names such as "Work laptop" and "Old phone".
- The server token is 32 random bytes for each run, as in every E2E run. The
  database is `atode_e2e_<pid>_<hex>`, and the harness drops it at the end.

### Two values are replaced before a capture

The capture changes two values in the page, and no other:

1. The server URL field of the options page holds `http://localhost:<port>/`
   in the run. The capture sets the field to `https://atode.example.com/`.
   A free port changes in each run, and `localhost` is not what a user types.
2. The token panel of the web app holds a real token of the run's server.
   The capture sets its text to `atode_` plus 43 `A`, the placeholder that
   `.gitleaks.toml` already allows. The capture code builds it at run time.

The replacement runs after the state is reached, so the layout and all other
text are those of the real app. `docs/screenshots/README.md` states this.

### Sync states

- "Sync waits": the extension connects through `TooManyProxy`, which moves
  from `e2e/scenarios/gh38_backoff_test.dart` to `e2e/lib/` with no change in
  behavior. While it refuses, one save makes the popup show the wait.
  Since extension 0.13.0 (GH-77, Part 4), a `429` is no answer: the save
  waits in the outbox, and the popup shows the last links shown with a line
  that says so (GH77-AC38, AC40).
- "Account full": the server runs with `ATODE_MAX_LINKS_PER_ACCOUNT` equal to
  the number of seeded links, and one more save makes the account full.
  Since extension 0.13.0, the save waits in the outbox, and the popup shows
  the message of the server (GH40-AC19, GH-77 decision 28).
- Before setup, a save has no server, so it waits in the outbox and the
  badge is `…` (GH77-AC38). The saves go to the server after "Connected."
  (GH77-AC39). This changed with #88.

### Images

- PNG, device scale factor 2, full page. Widths: popup 360, options 800,
  web 1000 CSS px.
- Light and dark for the main web states, through
  `Page.emulateMediaFeatures` (`prefers-color-scheme`), in
  [puppeteer 3.29.0](https://pub.dev/packages/puppeteer/versions/3.29.0),
  which the E2E checks already use. No new dependency.

### The gallery page

The capture writes `docs/screenshots/README.md` from the list. A "Made from"
block names the commit, the versions of the extension, the web app, and the
server, and the Chrome version. The test compares all other lines.

## Dependencies and order

- The extension 0.5.0 and server 0.6.0 releases land on `main` first. The
  final capture runs on `main` after them, and the gallery page names the
  versions.
- #27 (client sign-in) and #13 (admin site) add their screens later.

## Risks

- The text check reads the DOM, not the pixels. A background image or a
  canvas could show text that the check does not see. Atode has neither.
- A new screen that nobody adds to the list is not in the gallery. No test
  can find a screen that does not exist in the list. The issue template for a
  new surface should name the gallery.
- The images change in each run (times and dates), so a new capture always
  shows a diff. Capture when the UI changes, not on each commit.
- `atode.nakamadevs.com` shows in one image, as the default that the options
  page suggests. It is the public address of the project, not private data.

## Open questions for the owner

None blocks the build. The work continues with the recommendations.

1. Should the options image hide the default server `atode.nakamadevs.com`?
   Options: (a) keep it, because the product shows it; (b) replace it with
   `https://atode.example.com/`. Recommendation: (a).
2. Should the gallery page replace the three M10 images in future release
   notes? Options: (a) no, release evidence stays as it is; (b) yes.
   Recommendation: (a).
