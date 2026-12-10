## Evidence

This release holds one change, from #17. The link store, the sync loop, the
saver, the sync settings, and `StorageArea` moved from the extension to the
new pure-Dart package `packages/atode_local`, so the mobile app can use the
same code. The extension behaves as before. The storage keys and the stored
JSON do not change, so an installed extension keeps its links, its queue,
and its token.

What changed in the code:

- The settings store is an interface, `SyncSettingsStore`. The extension
  uses `StorageAreaSyncSettings`, with the same key `atode.settings.v1`.
- The package save call is `LinkSaver.save(url:, title:)`, with no badge
  and no tab. The extension keeps the badge and the tab code in `TabSaver`.
- `ChromeStorageLinkStore` is now `StorageAreaLinkStore`.

| Check | Result | File |
|---|---|---|
| GH17-AC1: no `dart:io`, `dart:html`, `dart:js_interop`, `package:web`, or Flutter import in the package | passed | `pure_dart_test.dart` in `mise run verify` |
| GH17-AC2, AC3: the M2 `linkStoreContract` suite and the M5, M11, and #38 sync tests in the package, on the VM and in Chrome | passed | `packages/atode_local/test/` in verify |
| GH17-AC4: `LinkSaver.save` with a URL and a title | passed | `link_saver_test.dart` in verify |
| GH17-AC5: the syncer with a settings store that is not a `StorageArea` | passed | `link_syncer_test.dart` in verify |
| GH17-AC6: the moved code reads and writes a snapshot of the 0.6.0 storage the same way | passed | `storage_snapshot_test.dart` in verify |
| GH17-AC7: local E2E (`mise run e2e`, real Chrome and a local server) on commit `3cd34b5` | 39 passed | `e2e-output.txt` |
| GH17-AC8: the extension declares none of the moved names | passed | `no_moved_classes_test.dart` in verify |
| Version 0.6.1 in the manifest and the pubspec | passed | `manifest_test.dart` and `test_extension_build.py` in verify |

The M3, M5, and M11 E2E scenarios did not change in this release.

The moved tests changed only in their imports and the new class names,
with one exception. A #38 test checked the popup text through
`PopupController`, which stays in the extension. In the package, it checks
the view fields, and `popup_controller_test.dart` still checks the text of
that view.

Not verified:

- No test updates an installed extension in place. GH17-AC6 reads a
  snapshot that the 0.6.0 code wrote, which covers the stored data. The
  owner can load this release unpacked into the Lecksfrawen profile and
  check that the saved links and the token are still there.
- The CLI (`packages/atode_cli`) still has its own copy of the sync code.
  This release does not change the CLI.

Files:

- `e2e-output.txt`

No file holds a token or an IP address. The GH17-AC6 fixture holds a fake
token only.
