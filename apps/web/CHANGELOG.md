# Changelog

All notable changes to the Atode web app are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those lines
under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.1.3] - 2026-12-10

### Changed

- The session of the web app now ends 30 days after its last use, not 7
  days after sign-in. The server sets the cookie again while the person
  uses the web app (#54). The web app code has no change but the generated
  client.

## [0.1.2] - 2026-12-10

### Fixed

- A revoked device reads "last used never · revoked". Before, the page
  joined the two texts as "neverrevoked" (#47).

## [0.1.1] - 2026-12-10

### Fixed

- The page removes `?signin=failed` or `?signin=not-invited` from the
  address after it reads it. A reload or a bookmark no longer shows an old
  sign-in result, for example after a browser restores an old sign-in tab
  (#43).

## [0.1.0] - 2026-12-09

### Added

- The web app at `/` of the server: sign in with GitHub, see your
  newest 500 saved links, and see your devices (M10, #12).
- Add a device and get its token once, with a copy button. Rotate a device's
  token or revoke the device, each after a confirmation on the page (M10,
  #12).
- Sign out ends the session and clears its cookie (M10, #12).
