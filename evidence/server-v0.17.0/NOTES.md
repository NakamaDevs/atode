## Evidence

Production runs this version since 2026-12-28. The deployed build is
`0.17.0-669298bed868`, GitHub deployment 8898063738. The tag is on a later
commit, which adds this evidence.

The server image ships the web app 0.8.0 with the new navigation of
[#133](https://github.com/NakamaDevs/atode/issues/133): Saved links first,
Sessions, and Settings. It also ships the admin app 0.3.0. There is no
migration.

| Check | Result | File |
|---|---|---|
| `mise run deploy` | installed `0.17.0-669298bed868` | `deploy-output.txt` |
| `mise run smoke` | passed | `smoke-output.txt` |
| `mise run schema:deployed` | passed | `schema-deployed-output.txt` |
| `mise run e2e:deployed` | 33 passed, 72 skipped, 0 failed | `e2e-deployed-output.txt` |
| `mise run verify` | passed in the pre-push hook of 669298be | none |

Known limits: the first deploy attempt of 2026-12-28 failed in the main
checkout, because its `.dart_tool/package_config.json` still named
serverpod 3.4.13. `dart pub get` with the Dart of `mise.toml` fixed it.

Not checked: the web app in a real browser with the owner's account, and the
self-hosting compose file with this image.
