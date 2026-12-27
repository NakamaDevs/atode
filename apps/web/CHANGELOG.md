# Changelog

All notable changes to the Atode web app are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those lines
under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.8.0] - 2026-12-27

- A release has an offline demo of the web app, `atode-web-demo-<version>.zip`,
  with a `SHA256SUMS` file. The demo has sample links, keeps the changes in the
  browser, and makes no network call. The app itself does not change (#147).
- Open Saved links first. Switch between Saved links, Sessions and Settings
  with top tabs, a sidebar or the phone menu. Keep your search as you
  navigate. The web and Flutter themes share the design tokens (#133).
- The shared packages can list the sessions of a local copy (#126).
  Nothing changes for the user.
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.
- A contract test compares the destinations, labels, order and selected
  state with the saved navigation iteration. Nothing changes for the user
  (#143).

## [0.7.0] - 2026-12-19

- The build refuses a worktree with no `.dart_tool/package_config.json`. Dart
  would silently use the packages of another checkout. Nothing changes for
  the user.
- The page `/delete-account` offers a backup of all data first, and the
  deletion of the account second (#105, #106). A person with no session
  signs in and comes back to the page. A deletion needs a sign-in of the
  last 10 minutes and the typed account name. The account page links to it.
- The Sessions page lists the sessions that the extension saved, newest
  first (#109). It shows the links of a session, 50 at a time, renames a
  session, and removes its tag. The links stay. This version needs a
  server with `account.listSessions`.
- The list of saved links has every link (#108). The next links load
  before the end of the list. The page holds only the rows near the
  window, so it stays fast. Before, the list ended at the newest 500
  links.
- A reload shows the list at the same place (#108).
- Search and filter all links on the server (#99). The search reads the
  title, the URL, the tags, the summary, the note, the highlights, and the
  article text. The filters are the state, tags, highlights, article text,
  source, a saved date range, and one `customAttributes` path and value.
  "Show more" reads the next page of 50 links. The page address holds the
  search, so a person can share or bookmark it. This version needs a
  server with `account.findLinks`.
- The generated `atode_client` has the new `omit` option of
  `link.changes` (#77). The web app does not use it, so nothing changes for the
  user.

## [0.6.0] - 2026-12-15

- The `atode_client` comment of `link.putAttributes` says that the server
  merges the `atode` namespace (#83). The client code does not change.
- `atode_core` merges the `atode` namespace of a link by highlight
  (#82). This component does not write the namespace, so nothing changes
  for the user.
- The archive view reads 500 archived links at a time, newest archive
  first (#69). "Show more" reads the next 500. A large archive opens
  fast, and a delete between two reads skips no link. "Select all"
  selects the links that the view shows. This needs server 0.15.0.
- The generated server client has the optional `build` parameter of
  `link.changes` and `link.list`, and the error `ClientUpdateRequired`
  (#77). The web app does not call the link feed, so nothing changes for
  the user.

## [0.5.0] - 2026-12-15

- The account page has a "Backups" section (#71). For each device that
  reported a backup, it shows the time, and "Good" with the link count or
  "Failed" with the reason. The devices write the backups to iCloud Drive
  or Google Drive; the server has only the reports. A server that gives no
  reports does not stop the rest of the page.
- "Archived links" opens the archive view (#69). Delete one archived link,
  or select some or all and delete them in one action. The page asks first
  and says how many links go. A delete cannot be undone. The other devices
  drop the links at their next sync.
- The shared client package can now send its server calls through an HTTP
  client that the app selects (#21). Only the mobile app uses that. This
  component does not change what it does.
- The Serverpod client is 4.2.0, from 3.4.13 (#63). An HTTP error from the
  server and a network failure are now different error types. The behavior
  does not change.
- Links from the server carry `customAttributes` (#41). The app does not
  show or change them yet.

## [0.4.0] - 2026-12-14

### Changed

- The web app has the shadcn/ui look of the Flutter apps (#65): zinc with the
  cyan accent, radius 5.8 px, Inter, and the luma style, in light and dark.
  The dark theme follows the system setting. Inter comes from the app's own
  origin. The behavior does not change.

## [0.3.0] - 2026-12-12

### Added

- "Recovery email" on the account page (#55): set, change, and remove the
  address. The address counts after the person opens the link in the
  message.
- "Or get a link by email" on `/recover` (#55), and the pages of the two
  links: `/verify-email` and `/recover-email`. After a recovery link, the
  person makes a new passkey and sees the lists of passkeys and devices.
- A development build for `sentry local` (#36): `mise run web:build:dev`
  writes `build/web-dev/`, which reports uncaught errors to
  `http://127.0.0.1:8969`. The release build does not change, and the
  build fails if it holds the reporter.

## [0.2.0] - 2026-12-10

### Added

- Sign in with a passkey (#53). The sign-in page has "Sign in with a
  passkey" first and GitHub second.
- An invite link from the admin site opens `/invite`: the person gives a
  name and makes a passkey, and the account is ready. The link works one
  time (#53).
- The "Sign-in" section lists the passkeys of the account. The person can
  add a passkey, give it a new name, and delete it. The last sign-in method
  cannot be deleted (#53).
- A recovery code: the "Sign-in" section makes one and shows it one time.
  A new code replaces the old one. `/recover` takes the code and then asks for a new
  passkey (#53).
- "Add GitHub sign-in" adds GitHub as a second sign-in method (#53).
- The device list shows how each device signed in, and a device that
  signed in through the browser has no token to make again (#53).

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
