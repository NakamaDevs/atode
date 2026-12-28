# Changelog

All notable changes to the Atode admin app are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those lines
under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.3.0] - 2026-12-28

- The shared stylesheet includes navigation tokens for Atode (#133). The
  admin controls keep their current layout.
- The build refuses a worktree with no `.dart_tool/package_config.json`. Dart
  would silently use the packages of another checkout. Nothing changes for
  the user.

## [0.2.0] - 2026-12-14

### Changed

- The admin site has the shadcn/ui look of the Flutter apps (#65): zinc with
  the cyan accent, radius 5.8 px, Inter, and the luma style, in light and
  dark. The dark theme follows the system setting. The behavior does not
  change.

## [0.1.0] - 2026-12-14

### Added

- The admin app on the admin port (8090): sign in with the "Atode Admin"
  GitHub OAuth App, see every account with its live links and devices, see
  the devices of one account, and revoke a device after a confirmation on
  the page (#13).
- Invite links (#53): the admin makes a link for a new person, with a
  note. The page shows the link one time, with "Copy". The link works one
  time for 7 days. The list shows each invite and its state, and the admin
  can cancel an open invite.
- A recovery invite for one account (#53): the person opens the link and
  makes a new passkey for that account.
