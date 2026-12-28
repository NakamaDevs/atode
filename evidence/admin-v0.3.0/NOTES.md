## Evidence

The admin app ships in the server image, on the admin port (#13). Production
runs it in server `0.17.0-669298bed868` since 2026-12-28. This version adds
the navigation tokens of
[#133](https://github.com/NakamaDevs/atode/issues/133) to the shared
stylesheet. The admin controls keep their layout.

| Check | Result | File |
|---|---|---|
| `dart test` in `apps/admin` | 25 passed | `admin-test-output.txt` |
| `mise run admin:build` | built | `admin-build-output.txt` |
| Deployed admin port | asks for the exe.dev login (401) | `smoke-admin-lines.txt` |
| `mise run verify` | passed in the pre-push hook of 669298be | none |

Not checked: the deployed admin site in a browser. It needs the owner's
exe.dev and GitHub sign-in.
