# GH-59 spec: the desktop app ID changes to com.nakamadevs.atode.desktop

Issue: [#59](https://github.com/NakamaDevs/atode/issues/59).
Related: [gh-30-desktop-app.md](gh-30-desktop-app.md) (the desktop app and
its token storage), and the mobile app ID change in
[gh-19-ios-share-extension.md](gh-19-ios-share-extension.md).
Release: the next desktop minor version, `desktop-v0.3.0`.

## Owner decision

On 2026-12-14 the owner decided that every Atode app uses the
`com.nakamadevs` prefix, to match the nakamadevs.com domain. The desktop app
moves from `dev.nakamadevs.atode.desktop` to `com.nakamadevs.atode.desktop`.

## What we checked first

The issue expects the token from the earlier version to be lost, because
macOS ties a Keychain entry to the app. We read the code and the installed
0.2.0 app before we changed anything:

- The app keeps its sign-in with `MacKeychainVault` of `atode_cli`: a
  generic password in the login Keychain with the service
  `dev.nakamadevs.atode` and the profile name (`desktop`) as the account
  (GH-30 spec, "Token storage"). Neither part comes from the bundle ID.
- The links and the settings are in
  `~/Library/Application Support/atode/desktop`. That path does not come
  from the bundle ID either.
- The installed 0.2.0 has an ad hoc signature (`codesign -dv`:
  `Signature=adhoc`, no team). macOS trusts a Keychain entry for the
  program that wrote it, which for an ad hoc signature is that exact
  build. So every update of the unsigned app can make macOS ask for the
  login password once. That is true with or without a new ID.
- On the owner's Mac, no file in `~/Library/Preferences`,
  `Saved Application State`, `Application Support`, `Caches`,
  `HTTPStorages` or `WebKit` has the old desktop ID in its name.

## Decisions

1. **The new ID.** The macOS bundle ID and the Linux application ID are
   `com.nakamadevs.atode.desktop`. The macOS test target is
   `com.nakamadevs.atode.desktop.RunnerTests`.
2. **The Keychain service stays `dev.nakamadevs.atode`.** It is the shared
   service of the CLI, the MCP server and the app, with one account for
   each profile. A new service name would lose every sign-in, for the CLI
   too. A test keeps the name.
3. **No old item to remove.** The issue asks to remove the old Keychain
   item on the first start. There is no item of the old ID: the app keeps
   using the same item. Removing it would force a sign-in for no reason.
4. **What the owner sees after the update.** macOS can ask for the login
   password once for each item that a new build reads: Atode for the
   `desktop` item, and the bundled `atode` for the `mcp` item. Enter it and
   choose **Always Allow**. If the person chooses **Deny**, or the app
   shows the sign-in screen, sign in once. The release notes say this.
5. **Linux window matching.** The `.desktop` entry gets
   `StartupWMClass=com.nakamadevs.atode.desktop`. GTK takes the X11
   window class from the program name, which the runner sets to the
   application ID. The earlier `atode-desktop` did not match it.
6. **The rest stays.** The executable `atode-desktop`, the Linux package
   name `atode-desktop`, the device label, and the profile names do not
   change. The mobile, CLI and Alfred IDs are not part of this issue.

## Criteria

```gherkin
Scenario: GH59-AC1 Build the macOS app with the new bundle ID
  Given the desktop app sources
  When desktop:check runs
  Then the macOS bundle ID is com.nakamadevs.atode.desktop
  And the test target ID is com.nakamadevs.atode.desktop.RunnerTests
  And no desktop source has the ID dev.nakamadevs.atode.desktop
```

Proof: `mise run desktop:check`, and the E2E reads `CFBundleIdentifier`
from the built app.

```gherkin
Scenario: GH59-AC2 Build the Linux app with the new application ID
  Given the desktop app sources
  When desktop:check runs and the Linux package is built
  Then the Linux application ID is com.nakamadevs.atode.desktop
  And the .desktop entry has StartupWMClass=com.nakamadevs.atode.desktop
```

Proof: `mise run desktop:check` and `scripts/test_desktop_package.py`.

```gherkin
Scenario: GH59-AC3 Keep the sign-in of the earlier version
  Given the app keeps its token in the login Keychain
  When the app ID changes
  Then the Keychain service is still dev.nakamadevs.atode
  And the account is still the profile name
```

Proof: a unit test in `apps/desktop/test`.

```gherkin
Scenario: GH59-AC4 Run the desktop E2E with the new ID
  Given the macOS app built with com.nakamadevs.atode.desktop
  When the desktop E2E runs against a local server
  Then every GH30 check passes
```

Proof: `mise run desktop:e2e`.

## Not in this issue

- A Developer ID signature, which would stop the password prompt after
  each update (owner step in `docs/desktop.md`).
- The mobile, CLI and Alfred IDs.
