## Evidence

This folder has the evidence for the move of the iOS server calls to
`URLSession` (#21, GH21-AC12 to AC17). The record is
`docs/mobile-export-compliance.md`. It is not the evidence of a release.

- Commit: `fd79dfd`. The runs used its tree before the commit, so their
  output names `e1e7ad8` "with local changes".
- Build: mobile 0.5.0. The archive is iOS Release arm64, build number 1,
  **not signed**, not uploaded. The simulator runs used the debug
  simulator build.
- Tools: Flutter 3.50.2, Dart 3.14.2, Xcode 27.2 (27B52), macOS 27.2.1,
  Maestro 2.13.0.
- Devices: iPhone 18 Pro simulator with iOS 27.2, and the emulator
  Pixel_9_API_35 with Android 15.
- Each run used a local server and synthetic data. No run used an account
  or a real token.

| Check | Result | File |
|---|---|---|
| `mise run mobile:check`: analysis, format, 62 mobile tests with the 3 transport tests, and the Pigeon check | passed | no file |
| The 11 transport tests of `atode_client`, with the contract test against `serverpod_client` | passed | no file |
| ClientHello of the app on the simulator, on a port that only the app used (GH21-AC17) | The app sends the shapes of `URLSession` (`fb2f8823b76f`, `b4936095057e`). Before the change it sent the shape of `dart:io` (`0131f9b2852a`) | `tls-client-hello.jsonl` |
| Sync E2E on iOS (`mise run mobile:e2e:sync ios`) | all checks passed | `mobile-sync-ios-output.txt`, `ios-sync-connected.png` |
| Sync E2E on Android (`mise run mobile:e2e:sync android`) | all checks passed | `mobile-sync-android-output.txt` |
| Share E2E on iOS (`mise run mobile:e2e:ios`) | all checks passed | `mobile-ios-e2e-output.txt` |
| Swift tests of the host (`mise run mobile:test:ios`) | 4 passed | `mobile-ios-swift-tests-output.txt` |
| `scripts/mobile-ios-crypto-inventory.sh` on the unsigned archive | `ITSAppUsesNonExemptEncryption` is `false`. `cupertino_http.framework` is new. The engine binary did not change | `crypto-inventory-unsigned-archive.txt` |
| `mise run mobile:package` (the Android APK) | built | no file |
| The same inventory on the signed archive of release run 49362636486 (build 5801, hosted macOS runner) | The same libraries, imports, engine UUID, and Dart code marks. The build number, the signature, and each SHA-256 differ | `crypto-inventory-signed-archive.txt` |

Not checked: a real device.
