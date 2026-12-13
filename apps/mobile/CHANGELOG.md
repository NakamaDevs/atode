# Changelog

All notable changes to the Atode mobile app are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those
lines under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.1.0] - 2026-12-13

- The first mobile app, for Android (#18): share a link to Atode from
  another app, such as Chrome, and the app saves it on the phone, with no
  network. The app lists the saved links. It has no sign-in and no sync
  yet (#20); each new link is kept as a link to push.
- The application ID is `dev.nakamadevs.atode`. It is provisional until the
  first Play upload (#21).
- The release APK is signed with the debug key of the build machine, not an
  upload key. To install a later release, uninstall the earlier one first.
- `mise run mobile:check`, `mobile:pigeon`, `mobile:package`, and
  `mobile:e2e`. The root `mise run verify` does not need Flutter: it does
  not analyze or format `apps/mobile` (V2-AC4).
- The mobile scripts install only Flutter: `mise exec` no longer installs
  the other tools of the root config, which failed the first release run on
  the GitHub API limit.
