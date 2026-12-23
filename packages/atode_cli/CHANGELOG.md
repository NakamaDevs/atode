# Changelog

All notable changes to the Atode CLI are recorded here. The format follows
[Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and the
versions follow [Semantic Versioning](https://semver.org/). Each change adds
a `- ` line under `[Unreleased]`. The release workflow moves those lines
under the new version. See `docs/releasing.md`.

## [Unreleased]

- The shared packages can list the sessions of a local copy (#126).
  Nothing changes for the user.
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.
- A restore of a backup from before this rule keeps each article and adds
  no second link (#102).
- `atode backup` writes the links in parts, so it does not hold the library
  in memory (#94). The backup files do not change.

## [0.9.0] - 2026-12-23

- `atode list`, `atode search`, a command with a ref, and the Alfred search
  answer in less than 0.5 s with 150,000 links (#95). Before, each one took
  about 4 s, because it decoded every link. Now the CLI reads the links that
  it prints, and a search reads only the title and the URL of the others.
- A save with no connection clears nothing on a link that the server
  already has (#111). The CLI merges its local copy with the same rule as
  server 0.16.1.
- The build refuses a worktree with no `.dart_tool/package_config.json`. Dart
  would silently use the packages of another checkout. Nothing changes for
  the user.
- `atode import goodlinks --articles-for-new-links` reads the article only
  of a link that the server did not have at the start of the import (#41).
  The server keeps the articles it has. The summary counts the other links
  in `articles.skippedKnown`. The option is off by default.
- `atode delete-account` opens the deletion page of the server of the
  profile, also a self-hosted server. `--no-browser` prints the address.
  The page asks for the sign-in and the typed account name.
- The link store reads a link from its own line, not from its full file
  (#108). A sync page of 500 links that the store already has takes about
  20 ms for this step, not 1.2 s, with 150,000 links.
- The GoodLinks import reads each link of the library (#41). GoodLinks
  can leave out whole seconds of links when a search has a start time and
  no end time. On one library of 148,481 links, the import read only
  142,025. Each search now has an end time too, and the import reads all
  148,481.
- The GoodLinks import goes on when GoodLinks gives no answer for the
  article text of one link (#41). It tries 3 times, then it stores the
  link and its GoodLinks data with no article, and counts it in
  `articles.unavailable`. Three such links in a row stop the import, as
  before.
- The list cache compares the size and the time of a link file before
  and after it reads the file (#77). Before, a second program that wrote
  the file again with the same size during the read was not seen.
- The generated `atode_client` has the new `omit` option of
  `link.changes` (#77). The CLI does not use it, so nothing changes for the
  user.

## [0.8.0] - 2026-12-15

- `atode backup` keeps the article text of each link in the backup, in
  `articles/` (#41 step 3). `atode restore` sends the article texts that
  the account does not have, and never replaces one. With a server before
  0.15.0, the backup and the restore skip the articles.
- A profile keeps each link in one of 256 bucket files, not all links in
  one file (#77). With 150,000 links, `atode save` writes in 62 ms; it
  was 3.1 s. The first command after the update moves the links of
  `atode.links.v1.json` to the bucket files, about 16 s for 150,000
  links, and then removes that file. The settings, the sign-in, and the
  unsent changes stay. Update the CLI, the MCP server, and the desktop
  app together: an older version shows no links in a moved profile.
- A sync reads only the links that it changes, applies each page of the
  server when it comes, and saves its place. A first sync of a large
  library does not hold every link in memory, and a stopped sync
  continues.
- `atode list`, `atode search`, and a command with a ref still read
  every link: about 4 s with 150,000 links. A command with a URL reads
  one bucket file.
- The `atode_client` comment of `link.putAttributes` says that the server
  merges the `atode` namespace (#83). The client code does not change.
- `AtodeService.readArticle` reads the article text of one link from the
  server with `article.read` (#73 step 3). The desktop reader uses it.
  The CLI and the MCP server do not call it, so nothing changes for the
  user.
- The local sync pulls before it sends the queue of `atode` values, and
  it merges a pulled value into the queue by highlight (#82). So two
  devices keep the notes and the highlights of both. The CLI and the MCP
  server write no note yet, so nothing changes for the user.
- The local sync sends a queue of `atode` namespace values with
  `link.putAttributes` before it pushes the link states (#73). The desktop
  reader writes the note of a link there. With a server before 0.13.0,
  the queue waits and the rest of the sync runs. The CLI and the MCP
  server write no note yet, so nothing changes for the user.
- The CLI sends its build, `cli/<version>`, with each sync pull and with
  the server check (#77). A server with a minimum client version refuses
  a pull with no build.
- `atode import goodlinks` also sends the article text that GoodLinks has
  in its cache, as Markdown, to the server's article store (#41 step 3).
  It reads each link with `goodlinks link content <id> --format markdown
  --auto-download false`, so GoodLinks never downloads a page. A text of
  more than 1 MiB is skipped and counted. The summary has a new
  `articles` row, and the JSON summary an `articles` object. The reads add
  about 0.1 seconds for each link. `--no-articles` turns them off. A
  server before the `article` endpoint answers 404: the import then stops
  with the code `articles_unsupported` and says to use `--no-articles`.

## [0.7.0] - 2026-12-15

### Added

- `atode backup <folder>` writes a backup of the local copy in the format of
  the desktop app, and `atode restore <backup folder>` brings the links of a
  backup back into the account (#72). The restore shows a plan, asks first,
  never deletes a link, and never makes a second copy of one.
- `atode import goodlinks` keeps all GoodLinks data of each link (#41): every
  field of the link object and every highlight, in the `goodlinks`
  namespace of `customAttributes`. It reads highlights with
  `highlight search`, a read-only command. It never changes a link that the
  account already holds. The summary counts the highlights, the size
  of the namespace values, and their results (updated, unchanged, not
  found, skipped). A checkpoint of
  an older version makes the next run read the library from the start.
- `atode list --json` prints `customAttributes` of each link (#41).
- `atode delete <ref-or-url>...` deletes archived links, then syncs (#69).
  It refuses a link that is not archived and then deletes nothing. A
  delete cannot be undone.

### Fixed

- `atode import goodlinks` no longer misses links of a large GoodLinks
  library (#41). GoodLinks compares fractions of a second that it does not
  show, and it gives links with one saved time in an order that is not
  stable. The importer skips links that it read before, and its default
  page is 1,000 links, from 250. On a library of 142,025 links, the old
  pager missed 945 links and could stop with "goodlinks gave the same links
  for another --offset"; the new one reads all of them.

### Changed

- The Serverpod client is 4.2.0, from 3.4.13 (#63). An HTTP error from the
  server and a network failure are now different error types. The behavior
  does not change.
- `atode_core` has a new reporter for `sentry local`, for development
  builds only (#36). The CLI does not import it, so the CLI does not change.

## [0.6.0] - 2026-12-10

### Added

- `atode login` signs in in the browser (#53). The CLI listens on
  `127.0.0.1` on a free port, opens the sign-in page of the server, and
  gets a one-time code back (PKCE). The person signs in with a passkey, or
  with GitHub and then "Allow". The person copies no token. When the browser
  does not open, the CLI prints the address. The CLI waits 5 minutes. A
  request on the port that is not the answer of the sign-in does not end
  the wait.
- `atode login --no-browser` prints the sign-in address and opens no
  browser (#53). The address works in a browser on the same computer only.

### Changed

- `atode login --token` and `ATODE_TOKEN` work as before. `--token` is now
  for a computer with no browser.
- `atode logout` ends a device session on the server, then deletes it from
  the token store. The JSON document has a new field, `revoked`.

## [0.5.0] - 2026-12-10

### Changed

- Sign in once (#54): `atode login` trades the pasted token for a device
  session, an access token of 1 hour and a refresh token that changes at
  each refresh. Both are in the Keychain or the Secret Service entry of the
  profile. The pasted token works one time. A profile from an earlier
  version trades its token at its next call. A profile that is not used for
  30 days is signed out. With `ATODE_TOKEN` nothing changes: the token is
  sent as it is.
- Two commands of one profile at the same time make one refresh: the
  refresh holds the lock file `auth.lock` in the profile folder (#54).
- After the trade, the checkpoint of a GoodLinks import made with the
  pasted token belongs to other credentials. Run the import with
  `--restart` (#54).

## [0.4.1] - 2026-12-10

### Added

- A release now has `atode-cli-<version>-macos-arm64.tar.gz`, the binary
  for an Apple Silicon Mac, and `SHA256SUMS` has its line. The binary is
  not signed with a Developer ID: after a download in a browser, run
  `xattr -d com.apple.quarantine atode`. See `docs/cli.md` (#50).

## [0.4.0] - 2026-12-10

### Added

- `atode mcp serve` stops with exit code 1 when the Atode desktop app turned
  the MCP server off: the field `mcp_enabled: false` in the settings of the
  profile (#30). A missing field means on. A sign-in keeps the switch.
- `atode alfred search`, `atode alfred save`, and `atode alfred sync`, the
  commands that the Alfred workflow calls (#28). The search prints the
  Script Filter JSON of Alfred. The save takes a URL or the frontmost
  browser tab as JSON. The sync runs only when the last one started more
  than 10 minutes ago.

## [0.3.0] - 2026-12-10

### Added

- `atode mcp serve` runs the Atode MCP server on standard input and output,
  so an AI assistant such as Claude Code can save, find, and change links.
  It uses the profile `mcp`, with its own token and local copy; sign it in
  with `atode login --token --profile mcp`. See `docs/mcp.md` (#29).
- `atode` now ends within 2 seconds when standard output is closed.
- `LocalLinkPort` and `serveMcp` in `package:atode_cli`, for the desktop
  app.

## [0.2.0] - 2026-12-10

### Added

- `atode import goodlinks` copies a GoodLinks library to the account, on
  the Mac where GoodLinks runs. It reads with the `goodlinks` CLI and
  `link search` only, so it never changes GoodLinks. It keeps the saved
  time, the read time, the favorite state, and the tags (#39).
- `--dry-run` reads and counts the library and sends nothing. A real
  import shows the server and the count of the last dry run, and waits
  for `yes`; `--yes` skips the question.
- The import keeps a checkpoint with no link data. After a stop, a
  failure, or Ctrl-C, the same command goes on. A second run adds no link.
- The import stops with a clear message at the link limit of the account,
  and goes on after the limit is raised.
- `package:atode_cli` exports the import (`GoodLinksImport`,
  `ImportSink`) for the desktop app.

## [0.1.0] - 2026-12-10

### Added

- `atode`, the Atode command-line client, for Linux x64 and Linux arm64. The
  macOS binary comes in a later release; on a Mac, build it with
  `mise run cli:build` (#34).
- `atode login --token` signs in with a token from the web app. The token
  comes on standard input, never as an argument. It goes to the macOS
  Keychain or to the Secret Service (`secret-tool`), never to a file.
  `ATODE_TOKEN` gives the token on a system with no secret store.
- `atode save <url>` saves a link in a local copy. It works with no network,
  and the link syncs later.
- `atode list` and `atode search <words>` read the local copy, so they
  answer at once and need no network.
- `atode read`, `unread`, `archive`, and `open` take a link by its ref or
  its URL.
- `atode sync` sends local changes in batches of at most 100 and gets the
  changes of other devices. After a `429` it waits and tries again, and
  keeps every unsent change.
- `--json` on every command writes one `atode.cli.v1` document.
  `--profile <name>` keeps a second token and local copy, for example for
  the Alfred workflow.
- `package:atode_cli` is a library too: `AtodeService`, `TokenVault`,
  `SignIn`, and the file store, for the Alfred workflow, the MCP server, and
  the desktop app.
