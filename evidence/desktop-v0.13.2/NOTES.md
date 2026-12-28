## Evidence

This is the first desktop release that the workflow signs with a Developer ID
and that Apple notarizes ([#158](https://github.com/NakamaDevs/atode/issues/158)).
The spec is `docs/specs/gh-158-macos-developer-id.md`. The app has no other
change since 0.13.1.

**The real signature, the notarization, and Gatekeeper run only in the
release workflow.** The checks in this folder ran before it, on a Mac, with
an ad hoc signature and no Apple credential. They do not prove the Developer
ID signature or the notarization.

| Criterion | Evidence before the release | State before the release |
|---|---|---|
| GH158-AC1: sign and notarize each desktop release | A rehearsal of the signing order with an ad hoc signature | Not checked with the Developer ID or with Apple |
| GH158-AC2: publish no unsigned app | `scripts/test_release.py` checks the jobs of the workflow | No release run yet |
| GH158-AC3: record what Gatekeeper says | None. The `notarize` job writes `desktop-gatekeeper-output.txt`, an asset of the release | Not checked |
| GH158-AC4: keep the signing credentials off the runner | `scripts/test_release_credentials.py` and `scripts/test_release.py` | No release run yet |
| GH158-AC5: start the app and the MCP server in the hardened runtime | In the rehearsal, the bundled `atode` binary printed its version with the hardened runtime | The full app: not checked with this version |

The checks ran on `20373ba3` plus the version bump of this release.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check` (analyze, format, and widget tests): 200 passed, 29 skipped | Passed | `desktop-check-output.txt` |
| `mise run desktop:e2e`: sign-in, save, sync, read, archive, settings, sign-out, and the bundled MCP server, against a local server: 3 passed | Passed | `desktop-e2e-output.txt` |
| A local build and its self-check in an empty folder | Passed | `local-build-output.txt` |
| `mise run desktop:notarize:rehearse`: the signing order of the release and the hardened runtime, with an ad hoc signature | Passed | `desktop-rehearse-output.txt` |

`local-build-output.txt` and `desktop-rehearse-output.txt` are about builds
on a Mac, **not about the files of this release**. The SHA-256 in
`local-build-output.txt` is not the sum of a release file.

Known limits:

- The notarization ticket is on the `.dmg`, not on the app in it. A Mac with
  no network can refuse the first start of a copied app.
- macOS can ask one more time for access to the Keychain items at the update
  to this version. `docs/desktop.md` tells you what to do.

### Not checked

Before the release:

- The Developer ID signature, the notarization, the stapled ticket, and
  Gatekeeper.
- The self-check of the full app with the hardened runtime. The local
  self-check used the build before the rehearsal, with no hardened runtime.
- The first start of the downloaded `.dmg` on a Mac that never had Atode.
- The update of an installed 0.13.1, and its Keychain prompts.
- The Linux package. The release workflow builds it and runs its self-check.
- Speed and memory with 150,000 links. The last measurement is in
  `evidence/desktop-v0.12.0/list-profile-macos.txt`.
