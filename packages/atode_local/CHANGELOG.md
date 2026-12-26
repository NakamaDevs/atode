# Changelog

All notable changes to `atode_local` are recorded here. The format follows
[Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/). The package
does not ship on its own: it ships inside the clients that use it, so each
change also needs a line in the changelog of each client.

## [Unreleased]

- `TagMatch` finds the links that have a tag, and `SessionLinks` gives the
  sessions of a `KeyedLinkStore` (#126).
- `LinkSyncer.changeAll` changes many links with one write of the queue and
  one of the store (#126).
- `KeyedLinkStore` keeps a list cache on a `PartitionedStorageArea`
  (#77): a list reads again only the partitions that changed.
- The move of the old single value skips a link that has its own key.
### Added

- The local copy keeps `customAttributes` and its clock of each link (#41).
  A local change (read, tags) does not remove them on the server.
- `SettingsCredentialStore` keeps the refresh token in the sync settings
  and the access token in a second storage area (#54).
- `SyncSettings.parseServerUrl` and `SyncSettings.withToken` (#54).
- The local link store (`StorageAreaLinkStore`), the sync loop
  (`LinkSyncer`), the saver (`LinkSaver.save(url:, title:)`), the settings
  interface (`SyncSettingsStore`) with `StorageAreaSyncSettings`, and
  `StorageArea`. They moved from the Chrome extension, with no change in
  behavior (#17).
