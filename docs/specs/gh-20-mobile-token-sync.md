# GH-20 spec: paste a token and sync in the mobile app

Issue: [#20](https://github.com/NakamaDevs/atode/issues/20).
Parent spec: [v2-mobile-app.md](v2-mobile-app.md), criteria V2-AC15 to
V2-AC17. Related: [m5-extension-sync.md](m5-extension-sync.md) (M5-AC1,
M5-AC2), [gh-54-refresh-tokens.md](gh-54-refresh-tokens.md) (the device
session), and [gh-22-mobile-sign-in.md](gh-22-mobile-sign-in.md), which
keeps this token path as "Use a token instead".
Release: `mobile-v0.3.0`. Milestone: Mobile app v1.

## What changed since the v2 spec

- GH-54: a client does not send the pasted token on each call. `DeviceAuth`
  of `atode_client` trades it for a device session (an access token and a
  refresh token) and refreshes the pair. The client keeps the pair in a
  `CredentialStore`. `SettingsCredentialStore` of `atode_local` is that
  store for a client that keeps `SyncSettings`.
- #19 gave the app an iOS inbox. A link that the inbox saves goes through
  the same `MobileController.receive` as an Android share, so it is marked
  to push in the same way.

## Decisions

1. **One secure store for all secrets.** `SecureStorageArea` is a
   `StorageArea` on `flutter_secure_storage` 11.2.0: the Keychain on iOS,
   and on Android values that a Keystore key encrypts (the package default,
   RSA OAEP and AES-GCM). It holds the sync settings (`atode.settings.v1`,
   with the refresh token) and the access token (`atode.access.v1`). The
   file-backed `StorageArea` of the links never holds them.
2. **The same rules as the extension.** `SyncSettings.parse` (M5-AC1)
   checks the URL and the token. Save stores the settings, then makes one
   `list` call, and shows the M5-AC2 message: "Connected.", "The server
   refused the token.", or "Could not reach the server.". Invalid input
   shows the reason and stores nothing.
3. **The token never shows again.** After Save, the token field is empty.
   The screen shows the server URL and "A token is saved.". The app logs
   no token, and the share extension and the inbox never see it.
4. **Sync with `LinkSyncer` from `atode_local`.** The app syncs at start,
   on resume, after a save (the syncer's short delay), and on pull to
   refresh. No background sync: the syncer's timers run only while the app
   runs. After each sync the list reads the store again, so links from
   other clients show.
5. **A sync error has no server text.** The sync line shows
   `describeSyncError`, for example "Sync failed: the server refused the
   token." It never shows a server message or the token. Local saves keep
   working.
6. **Disconnect** clears the settings and the access token from the secure
   store, and sync stops. The links stay.
7. **Android Auto Backup excludes the secure store.** The rules exclude the
   shared preferences file of `flutter_secure_storage`
   (`FlutterSecureStorage.xml`), for full backup and for Android 12 and
   later. The Keystore key does not go to a backup, so a restored value
   could not be read.
8. **Plain `http` only for the local machine.** A real server uses `https`.
   The E2E server runs on the host with `http`, so Android allows cleartext
   only for `localhost` and `127.0.0.1` (a network security config), and
   iOS sets `NSAllowsLocalNetworking`. That iOS key also allows `.local`
   hosts, so the app itself refuses `http` to any host that is not
   `localhost`, `127.0.0.1` or `::1`, and stores nothing.
9. **The source of a phone link stays `manual`.** GH-18 decision 1 asked
   #20 to pick a new value. The server, the CLI, the extension, and the
   desktop app still refuse a source name that they do not know, so a new
   value would break sync for them. A new value needs its own issue that
   first makes every client accept unknown names.
10. **UI changes stay small.** #60 restyles the app later. This issue adds
    one settings screen, one sync line, and pull to refresh, with the
    current Material widgets.

## Criteria added by this spec

```gherkin
Scenario: GH20-AC1 Store the settings only in the secure store
  Given I enter a valid server URL and a token on the sync screen
  When I tap Save
  Then the secure store holds the settings under atode.settings.v1
  And the file-backed store holds no token
  And the token field is empty and the screen shows "A token is saved."
```

Proof: widget test.

```gherkin
Scenario: GH20-AC2 Refuse invalid settings
  Given the URL is not an http or https URL with a host, or it is an http URL to a host that is not this phone, or the token is shorter than 32 characters
  When I tap Save
  Then the screen shows the reason
  And the secure store holds nothing
  And the token field keeps the token
```

Proof: widget test.

```gherkin
Scenario: GH20-AC3 Check the connection after Save
  Given valid settings
  When I tap Save
  Then the app makes one list call
  And it shows "Connected.", "The server refused the token." or "Could not reach the server."
```

Proof: widget test with a fake check.

```gherkin
Scenario: GH20-AC4 Sync at start, on resume, after a save and on pull to refresh
  Given the app has settings
  When the app starts, comes back, saves a share, or I pull the list down
  Then the app asks the syncer to sync
  And after the sync the list shows the links in the store
```

Proof: widget test with a fake backend.

```gherkin
Scenario: GH20-AC5 Report a failed sync without secrets
  Given the server refuses the token
  When the app syncs
  Then a share still saves the link on the phone
  And the sync line shows "Sync failed: the server refused the token."
  And no text on the screen holds the token or a server message
```

Proof: widget test (V2-AC17).

```gherkin
Scenario: GH20-AC6 Disconnect
  Given the app has settings
  When I tap Disconnect
  Then the secure store holds no settings and no access token
  And the links stay
```

Proof: widget test.

```gherkin
Scenario: GH20-AC7 Sync with the local server on Android and iOS
  Given the local Serverpod server with a run token
  When the E2E pastes the URL and the token in the app, shares a link, and another client saves a link
  Then the shared link reaches the server
  And the other client's link shows in the app after a pull to refresh
```

Proof: `mise run mobile:e2e:sync` on the emulator and the simulator, with
screenshots (V2-AC16).

```gherkin
Scenario: GH20-AC8 Exclude the secure store from Android backup
  Given the Android manifest
  When mobile:check runs
  Then the backup rules and the data extraction rules exclude FlutterSecureStorage.xml
```

Proof: `mise run mobile:check`.

## Not in this issue

- Passkey and GitHub sign-in (#22).
- Background sync.
- Store uploads (#21).
- The restyle (#60).
