## Evidence

This folder has the evidence for the encryption record of the iOS app,
`docs/mobile-export-compliance.md` (#21). It is not the evidence of a
release, and it gives no export compliance answer.

- Commit: `8e1ea0d554e48c94ed27f5c7a9b300c71da04be4`.
- Build: mobile 0.5.0, build number 1, iOS Release arm64. The archive is
  **not signed** and it was not uploaded.
- Tools: Flutter 3.50.2, Dart 3.14.2, Xcode 27.2 (27B52), macOS 27.2.1.
- Simulator for the ClientHello test: iPhone 18 Pro, iOS 27.2.
- The tests used no account and no real token.

| Check | Result | File |
|---|---|---|
| `scripts/mobile-ios-crypto-inventory.sh` on the unsigned archive: each binary, its libraries, its imported crypto and network symbols, and the marks of BoringSSL in the Flutter engine | BoringSSL is in `Flutter.framework`. The Share Extension imports no crypto and no network symbol | `crypto-inventory-unsigned-archive.txt` |
| `scripts/tls_client_hello.py`: the ClientHello of the Dart SDK, of the app on the simulator, of Safari on the same simulator, and of `nscurl` | The app sends the ClientHello of `dart:io` (`0131f9b2852a`). The two Apple clients send a different one (`fb2f8823b76f`) | `tls-client-hello.jsonl` |
| The Dart program for the Dart SDK row of that test | It is the input of the test | `tls-probe.dart` |

Not checked: the signed archive of the release job, a real device, and the
build that CI makes. The record lists each one.
