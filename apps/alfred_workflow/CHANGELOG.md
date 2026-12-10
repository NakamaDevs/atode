# Changelog

All notable changes to the Atode Alfred workflow are recorded here. The
format follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/),
and the versions follow [Semantic Versioning](https://semver.org/). Each
change adds a `- ` line under `[Unreleased]`. The release workflow moves
those lines under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.1.0] - 2026-12-10

### Added

- The keyword `asave` saves the typed URL, or the frontmost tab of Safari,
  Chrome, Arc, Brave, or Edge (#28).
- The keyword `atode` finds saved links. Enter opens a link, Cmd+Enter
  marks it as read, and Alt+Enter archives it.
- `atode-login` asks for the token of a client in a dialog with hidden
  text, and the `atode` CLI stores it in the Keychain. `atode-logout`
  deletes it.
- The workflow calls the `atode` CLI (0.4.0 or later) with its own profile,
  `alfred`. It holds no binary and no token.
