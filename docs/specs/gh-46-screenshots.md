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
| `extension-popup-sync-waits.png` | The popup while sync waits after "too many requests" (429) |
| `extension-popup-account-full.png` | The popup when the account on the server is full |
| `extension-options-first-run.png` | The options page before setup |
| `extension-options-token-refused.png` | The options page after the server refused the token |
| `extension-options-connected.png` | The options page after a good connection |
| `web-signed-out-light.png`, `web-signed-out-dark.png` | The web app with no session |
| `web-not-invited-light.png` | The web app after a GitHub account that is not invited tried to sign in |
| `web-signed-in-light.png`, `web-signed-in-dark.png` | The web app with links and devices, one device revoked |
| `web-add-device-light.png`, `web-add-device-dark.png` | The token of a new device, shown once, with the placeholder token |
| `web-revoke-confirm-light.png` | The confirmation before a device is revoked |
| `web-error-light.png` | The message for a device with no name |

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name
starts with the criterion ID.

- **GH46-AC1** (unit, `e2e/test/screenshots_test.dart`): the PNG files in
  `docs/screenshots/` are exactly the files of the list. A file that is not
  in the list fails the test, and so does a list entry with no file.
- **GH46-AC2** (unit): `docs/screenshots/README.md` is exactly the text that
  the list renders, apart from the "Made from" block. So it shows each image
  with its sentence.
- **GH46-AC3** (unit): each PNG has the fixed width of its surface at device
  scale factor 2: 720 px for the popup (360 CSS px), 1600 px for the options
  page (800), and 2000 px for the web app (1000). The reader of the PNG
  header rejects a file that is not a PNG.
- **GH46-AC4** (unit): the text check accepts the synthetic text and refuses
  each of these: a URL or host that is not `example.com`, `example.org`,
  `example.net`, or a name under them; an `atode_` token that is not the
  placeholder; an IPv4 or IPv6 address; a URL with a host of one label; a text of 32 or
  more token characters; the word `localhost`. It reads any text with a dot
  between letters as a host, so it fails closed. The one host exception
  is `atode.nakamadevs.com`, and only in `extension-options-first-run.png`,
  because the options page suggests it as the default server.
- **GH46-AC5** (unit): `docs/screenshots/visible-text.txt` has one section
  for each list entry, and each section passes the text check of AC4.
- **GH46-AC6** (unit, `scripts/test_screenshots.py`): the evidence scan of
  `scripts/release.py` (`scan_file`) finds nothing in `visible-text.txt` and
  nothing in any PNG. The placeholder token is written as `atode_<placeholder>`
  in the text file, so the scan needs no exception.
- **GH46-AC7** (unit): the README has a "Screenshots" section that links to
  `docs/screenshots/README.md` and shows at least one image that is in the
  list.
- **GH46-AC8** (unit, `scripts/test_screenshots.py`): `mise.toml` has the
  `screenshots` task, it runs `scripts/screenshots.sh`, and the `verify` task
  does not run it.
- **GH46-AC9** (E2E, `mise run screenshots`, on demand): the task builds the
  extension and the web app, starts Postgres, and runs the capture against a
  local server with a new database. It writes every file of the list, the
  gallery page, and the text file. Before it writes an image, it runs the
  text check of AC4 on the visible text of the page, and it fails with no
  image written for that screen when the check finds something.
- **GH46-AC10** (E2E): the capture never reads `ATODE_E2E_SERVER_URL`. If the
  variable is set, the task stops with an error before it starts a browser.
  Chrome starts with a new temporary profile.
- **GH46-AC11** (manual): a person reads each PNG before the commit and
  confirms that it shows the state of its sentence and no real data.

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

- **GH46-AC12** (unit, `scripts/test_readme_overview.py`): a level flowchart
  holds each child of the level in one subgraph, each component on the other
  end of a connection that crosses the level, and each connection with its
  name. A connection with the direction `both` has two arrow heads.
- **GH46-AC13** (unit): the overview flowchart holds each top-level
  component. A connection between parts of two top-level components shows
  between those two components, with its name. A connection inside one
  component does not show.
- **GH46-AC14** (unit): the generator fails when a map component has no
  entry in `components.toml`, when an entry names no map component, and
  when the file of an entry does not exist.
- **GH46-AC15** (unit): the stack block reads the Dart SDK from `mise.toml`,
  Serverpod and Jaspr from `pubspec.lock`, the Chrome manifest version and
  the minimum Chrome from `manifest.json`, the production Postgres image
  from `deploy/compose.yaml`, and the local Postgres image from
  `scripts/server-db-up.sh`. Each row names its source file. A source that
  the generator cannot read is an error, not an empty cell.
- **GH46-AC16** (unit): the committed `README.md` is current: the check mode
  finds no difference. So `mise run verify` fails after a version change
  until someone runs `mise run readme:overview`.
- **GH46-AC17** (unit): the screenshots block names the version of the
  extension, the web app, and the server from the "Made from" block of
  `docs/screenshots/README.md`, and each image that it shows is in the
  gallery.
- **GH46-AC18** (unit): the README sections are in the order of the owner
  direction, and each level image exists and is under 300 KB.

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
- "Account full": the server runs with `ATODE_MAX_LINKS_PER_ACCOUNT` equal to
  the number of seeded links, and one more save makes the account full.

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
