# Changelog

All notable changes to the Atode mobile app are recorded here. The format
follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and
the versions follow [Semantic Versioning](https://semver.org/). Each change
adds a `- ` line under `[Unreleased]`. The release workflow moves those
lines under the new version. See `docs/releasing.md`.

## [Unreleased]

## [0.10.0] - 2026-12-29

- Android: "Sign in with a passkey" and "Sign in with GitHub", as on iOS
  (#22). The passkey sheet is the one of Android. GitHub opens in the
  browser, and only this app can get the answer. When the browser cannot do
  that, the app does not show the GitHub button. The token stays.
- Android: a sign-in that does not work says why, for example that this
  device has no passkey for the server (#22). The APK of the GitHub release
  has a debug key, so it signs in with a token only.

## [0.9.1] - 2026-12-29

- Each release also goes to the Google Play internal testing track (#67),
  beside TestFlight. The two builds have the same build number.
- The Fastlane files for the store uploads moved to `fastlane/` in the root
  of the repository (#157). The app does not change.
- Android: a shared link is no longer lost when Android makes the screen
  again, or ends the app, before the save (#169). The app keeps the share in
  a private file until it saves the link. The message "Saved" also stays
  when Android makes the screen again, if it is not older than one minute.
  Android backup leaves that file out.
- Android: the app reads a new share immediately when it is already open, for
  example beside another app in split screen (#169).

## [0.9.0] - 2026-12-27

- The app has three destinations: Saved links, Sessions, and Settings
  (#136). On a phone, a menu button opens a menu with the three. From 800
  pixels, they are tabs at the top. Archived links are inside Saved links,
  and the sync is inside Settings. Back closes the menu first. A share, a
  rotation, and another destination keep the place in the list.
- A row shows a marker of the site, the state (unread, read, or archived),
  and the date (#136). With large text, the row grows and the menu wraps
  its labels.
- A link in a session has the same swipe actions as in Saved links (#136).
  On iOS, a swipe from the left edge goes back.
- A tap on an icon button no longer leaves its tooltip on the screen
  (#136). A long press shows the tooltip.
- "Sessions" lists the sessions that "Save all tabs" of the extension saved,
  newest first, with the date and the number of links (#126). A session
  shows its links. "Archive all", "Rename", and "Remove session" change the
  full session, and the sync sends each change. The view also works with no
  network.
- "Open all" in a session opens the first link. The button then says "Open
  next (2 of 30)", and each tap opens the next link (#126).
- A row in the list shows the session of the link. A tap on the label opens
  that session (#126).
- "Filter by tag" shows only the links that have each tag of the filter
  (#126). It reads the local copy, so it works with no network.
- A swipe on a saved link shows more actions (#121). A swipe to the right
  shows the installed browsers: on iOS, Safari, Chrome, and Brave; on
  Android, each app that opens web links, with Chrome first. The buttons
  scroll when they do not all fit. A swipe to the left shows Share and
  Copy link. A tap still opens the link in the default browser. A screen
  reader gets each action without a swipe.
  Limit: on iOS, Safari opens only `https` links from Atode, because iOS
  has no `x-safari-http`. On an `http` link the Safari button opens
  nothing and says so. Atode never changes `http` to `https`.

## [0.8.0] - 2026-12-26

- The shared shad theme now checks its navigation colors and sizes against
  the web design (#133).
- The shared link store can search the titles and URLs with no decode of
  each link (#95). This app does not use it yet, so nothing changes for the
  user.
- A save with no connection clears nothing on a link that the server
  already has (#111). The app merges its local copy with the same rule as
  server 0.16.1.
- "Delete account…" on the sync screen opens the deletion page of the
  connected server in the browser, also for a self-hosted server. The
  app deletes nothing itself.
- "Sign out" replaces "Disconnect" on the sync screen (#110). It works as
  before.
- The list holds only the links near the screen in memory (#108). With
  150,000 links, the app opens the list from an index and reads a page
  at a time from disk.
- The list keeps its place (#108). New links from a sync do not move the
  rows, and the next start opens the list at the same link.
- The links of a first sync show while the sync runs (#108).
- The link store reads a link from its own line, not from its full file
  (#108). A sync page of 500 links that the store already has takes about
  20 ms for this step, not 1.2 s, with 150,000 links.
- The link list and the archive answer at once after a far scroll in a
  large library (#108). Each row now has the same height, with room for a
  title of two lines, so the app builds only the rows that it shows.
- The Android release build signs with the upload key when
  `ATODE_ANDROID_KEYSTORE` and `ATODE_ANDROID_KEYSTORE_PASSWORD` are set
  (#67). With no keystore it keeps the debug key, so the APK of the GitHub
  release does not change. `mise run mobile:bundle` builds a Play App
  Bundle and checks that the upload key signed it. The Fastlane lanes
  `mise run mobile:play:validate` and `mise run mobile:play:internal` check
  and upload that bundle to the Play internal track. They need the owner's
  Play service account file. No upload has run yet.
- The list cache compares the size and the time of a link file before
  and after it reads the file (#77). Before, a second program that wrote
  the file again with the same size during the read was not seen.
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.

## [0.7.4] - 2026-12-15

- The app does not keep the GoodLinks data of a link (#77). It asks the
  server to leave the `goodlinks` values out of each sync page, and it
  removes them from each answer of the server. With a library of 150,000
  imported links the store is then about 46 MB, not 205 MB. The server
  keeps the data, and the app shows the same as before. A link that the
  app already has keeps its GoodLinks data until the server sends the
  link again.

## [0.7.3] - 2026-12-15

- The iOS app is built with Xcode 27.2 and the iOS 27.2 SDK (#68). Before,
  the release used Xcode 26.6 and the iOS 26.5 SDK. From April 2027, App
  Store Connect accepts only builds made with the iOS 27 SDK. On iOS 27,
  system controls can look as they do in other apps built with that SDK.
- The list reads only the link files that changed since the last list
  (#77). With a large library the app reads every link one time at its
  start, not after each action.
- When the app moves the links of an old version, it never replaces a
  link that already has its own entry.
- The app widget takes the default server URL of the sync screen as a
  parameter (#87). The app still shows `https://atode.nakamadevs.com/`.
  The screenshot gallery gives a synthetic host, so no image shows the
  production host. Nothing changes for the user.

## [0.7.2] - 2026-12-15

- On iOS 17.4 or later, the Sync screen has "Sign in with GitHub" (#22),
  between the passkey and the token. It opens the Atode sign-in page in
  the system browser sheet, which shares the Safari session. The server
  gives a one-time code back to the app only, and the app trades it for
  a device session that it keeps in the Keychain. The first line then
  reads "Signed in with GitHub as <name>, on <host>."

## [0.7.1] - 2026-12-15

- A tap on a saved link opens it in the default browser: Safari on iPhone,
  unless the person chose another browser in Settings (#85). Before, a tap
  did nothing. When the link does not open, a message says so.

## [0.7.0] - 2026-12-15

- The `atode_client` comment of `link.putAttributes` says that the server
  merges the `atode` namespace (#83). The client code does not change.
- `atode_core` merges the `atode` namespace of a link by highlight
  (#82). This component does not write the namespace, so nothing changes
  for the user.
- The app sends its build, `mobile/<version>`, with each sync pull and
  with the server check (#77). A server with a minimum client version
  refuses a pull with no build.
- The app keeps a library of 150,000 links (#77). Each link lives in one
  of 256 small files, so a save writes one small file and not the full
  library. Before, each save and each link of a sync wrote the full
  library again: about 2 seconds for one link at that size. The first
  start after the update moves the links of the old single file.
- A sync applies each page of 500 links from the server when it comes,
  with one write, and saves its place, so a stopped sync continues (#76).

## [0.6.1] - 2026-12-15

- The Sync screen starts with one line about the connection (#22): "Sync
  is off.", "Connected to <host> with a saved token.", or "Signed in with a
  passkey as <name>, on <host>." The separate URL line and "A token is
  saved." are gone.
- When the iOS passkey sheet stops, the app names the passkey host (#22).
  iOS gives the same code for a cancel and for "no passkey", so the
  message says both: if iOS showed no passkey, the phone has none for
  that host. Make one in the Atode web app, or use a token.

## [0.6.0] - 2026-12-15

- The Serverpod client is 4.2.0, from 3.4.13 (#63). The behavior does not
  change.
- The local copy keeps `customAttributes` of each link from the server
  (#41). The app does not show or change them yet.
- The main list shows the links that are not archived (#69). The
  "Archived links" button opens the archive screen. Delete one link, or
  select some or all and delete them in one action. The app asks first and
  says how many links go. A delete cannot be undone. The other devices
  drop the links at their next sync.
- On iOS, the Sync screen has "Sign in with a passkey" (#22). It uses a
  passkey that you made in the Atode web app, and the server
  `https://atode.nakamadevs.com/` unless you type another one. The phone
  keeps the device session in the Keychain only. "Disconnect" then signs
  this phone out on the server too. The token path stays as it was, below
  the passkey button. Android gets the passkey button after #67.
- The app has the associated domain `webcredentials:atode.nakamadevs.com`,
  so iOS lets it use the passkeys of that host.

## [0.5.0] - 2026-12-14

- The iOS app goes to TestFlight (#21). Each mobile release uploads a build
  for the internal testers of the "Owner" group. Install it from the
  TestFlight app. The Android APK is still a file on the release page.
- On iOS the calls to your server use the network library of iOS
  (`URLSession`), so the TLS is the TLS of iOS (#21). The functions of
  the app are the same. Android does not change.

## [0.4.0] - 2026-12-14

- The screens use shad and the Atode theme (#60): zinc with a cyan accent,
  the luma style, and the Inter font. The app shows the light or the dark
  theme as the system setting says. The functions of the app are the same.
- Inter is in the app with its license (OFL 1.1). The app never gets a font
  from the network.
- The list bounces at its top on Android too. Pull it down to sync, as
  before.
- The sync screen fades in. On iOS, a swipe from the left edge still goes
  back, but the screen does not follow the finger.

## [0.3.0] - 2026-12-14

- Sync with your Atode server (#20): paste the server URL and a device
  token. The token stays in the Keychain on iOS and in the Keystore-backed
  store on Android, and Android backup leaves it out. The app syncs on
  start, on resume, after a save, and on pull to refresh, and shows the
  sync result with no token and no server text. The release APK now has
  the INTERNET permission.

## [0.2.0] - 2026-12-14

- The app ID is now `com.nakamadevs.atode` on Android and iOS, the owner's
  final ID. 0.1.0 used the provisional `dev.nakamadevs.atode`: a phone with
  0.1.0 must uninstall it first.
- The iOS app (#19), as a simulator build: share a page from Safari or
  another app to Atode. A small Share Extension with no Flutter writes the
  share to an inbox in the App Group `group.com.nakamadevs.atode`, and the
  app saves it when it starts or comes back. A bad inbox file moves to
  `rejected/`. A device build and TestFlight need the owner's team (#21).
- `mise run mobile:package:ios` builds
  `atode-mobile-<version>-ios-simulator.zip`, and `mise run mobile:e2e:ios`
  runs the iOS checks on the simulator with Maestro 2.13.0.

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
