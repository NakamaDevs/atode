# Changelog

All notable changes to the Atode MCP server are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those lines
under the new version. See `docs/releasing.md`.

## [Unreleased]

- The shared backup package can write a backup in parts (#94). The MCP
  server does not use it, so nothing changes for the user.
- The shared packages can list the sessions of a local copy (#126).
  Nothing changes for the user.

- `list_links`, `search_links`, and a tool with a ref do not keep the
  library in memory (#95). The first one with 150,000 links no longer takes
  about 4 s.

- A save with no connection clears nothing on a link that the server
  already has (#111). The local MCP server merges its local copy with the
  same rule as server 0.16.1.

- The build refuses a worktree with no `.dart_tool/package_config.json`. Dart
  would silently use the packages of another checkout. Nothing changes for
  the user.
- The list cache compares the size and the time of a link file before
  and after it reads the file (#77). Before, a second program that wrote
  the file again with the same size during the read was not seen.

- The generated `atode_client` has the new `omit` option of
  `link.changes` (#77). The MCP server does not use it, so nothing changes for the
  user.
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.
- A restore of a backup from before this rule keeps each article and adds
  no second link (#102).

## [0.5.0] - 2026-12-15

- The profile of the MCP server keeps each link in one of 256 bucket
  files (#77). `atode mcp serve` reads the library one time. After that
  a list or a search reads only the bucket files that changed: 17 ms to
  73 ms with 150,000 links, from about 4 s for each call. The first
  start after the update moves the links of the old file.
- The server sends its build, `cli/<version>`, with each sync pull
  (#77). A server with a minimum client version refuses a pull with no
  build.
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
- The local MCP server runs in the CLI, which now sends its build,
  `cli/<version>`, with each sync pull (#77). The tools do not change.

## [0.4.0] - 2026-12-15

### Added

- Links from the server carry `customAttributes` (#41). The MCP tools do
  not show or change them yet.

### Changed

- The Serverpod client is 4.2.0, from 3.4.13 (#63). An HTTP error from the
  server and a network failure are now different error types. The behavior
  does not change.
- The CLI has `atode delete` for archived links (#69). The MCP server gets
  no delete tool: a delete cannot be undone, and a tool call has no
  confirmation that a person sees. `docs/mcp.md` says so.
- `atode_core` has a new reporter for `sentry local`, for development
  builds only (#36). The MCP server does not import it, so the MCP server does not change.

## [0.3.0] - 2026-12-10

### Changed

- The profile of the MCP server can sign in in the browser:
  `atode login --profile mcp` (#53). `atode mcp serve` still opens no
  browser, and no tool changes. The error of a profile that is not signed in
  now names `atode login --profile <name>`.

## [0.2.0] - 2026-12-10

### Changed

- `atode mcp serve` uses the device session of the profile and refreshes
  it while it runs (#54). No tool changes.

## [0.1.1] - 2026-12-10

### Added

- `atode mcp serve` stops with exit code 1 when the Atode desktop app turned
  the MCP server off (`mcp_enabled: false` in the profile settings, #30).
- A release now has the macOS arm64 archive of the `atode` binary, which
  holds `atode mcp serve`. The binary is not signed with a Developer ID:
  after a download in a browser, run `xattr -d com.apple.quarantine atode`.
  See `docs/cli.md` (#50).

## [0.1.0] - 2026-12-10

### Added

- The local Atode MCP server: `atode mcp serve` in the `atode` binary, over
  standard input and output. Add it to Claude Code with
  `claude mcp add atode -- atode mcp serve` (#29).
- Five tools: `save_link`, `search_links`, `list_links`, `get_link`, and
  `set_link_state`. Each has an input schema and an output schema, and each
  result is also JSON text.
- The server works on the local copy of the profile `mcp`. A save or a
  change syncs at once, and a read first gets the changes of other devices
  when the last sync is more than 30 seconds old.
- A tool error is one short text. It never holds a stack trace or a token.
  A title in a result has no control characters and no invisible
  characters.
  With no sign-in, each tool says to run
  `atode login --token --profile mcp`.
- The remote server (`/mcp` over Streamable HTTP) is not in this release.
  It is #51.
