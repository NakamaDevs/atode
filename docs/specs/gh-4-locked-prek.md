# GH-4 spec: prek installs in locked mode

Issue: [#4](https://github.com/NakamaDevs/atode/issues/4).
Release: none. No component ships from this change.

`prek` 0.4.11 is pinned in `mise.toml`, but `mise.lock` has no URL or
checksum for it. So `MISE_LOCKED=1 mise install prek` fails with
`No lockfile URL found for prek@0.4.11`, and a fresh checkout installs the
tool that runs the `pre-push` gate without a checksum check.

## Why `mise lock` does not fill it in

`mise lock` (mise 2026.10.18) checks GitHub artifact attestations before it
writes an aqua entry. For prek, that check fails with `signer workflow
mismatch` and `could not load the TUF trust root needed to verify the
signature`. It fails the same way for prek 0.4.11, 0.5.11, and 0.5.12, so a
newer prek does not help. The attestations themselves are valid:
`gh attestation verify <file> -R j178/prek` passes for both files, and the
signer is `j178/prek/.github/workflows/release.yml@refs/heads/master`. That is
the `signer_workflow` that the aqua registry expects.

So we keep prek 0.4.11 and write its two platform entries by hand, the same
way the Dart checksums went in. Each SHA-256 comes from the `.sha256` file
that the prek release publishes next to the archive. A later `mise lock`
skips prek and keeps the entries as they are.

## Criteria

Each criterion names its proof. A test proves a criterion when its name
starts with the criterion ID. Criteria with an evidence proof need the network
and a clean mise cache, so they run by hand, and the output goes on the issue.

**GH4-AC1.** Given `mise.toml` and `mise.lock`, then every tool in `[tools]`
has a `mise.lock` entry at its pinned version, and that entry has a `url` and a
`sha256:` checksum for each platform in `lockfile_platforms`. Proof: script
test.

**GH4-AC2.** Given the prek entries in `mise.lock`, then each `url` is the
prek release archive for that platform
(`https://github.com/j178/prek/releases/download/v0.4.11/prek-x86_64-unknown-linux-gnu.tar.gz`
and `.../prek-aarch64-apple-darwin.tar.gz`), and each checksum is the value in
the release's `.sha256` file for that archive. Proof: script test for the URLs;
evidence for the checksums (`gh release download` and `shasum -a 256`, and
`gh attestation verify`).

**GH4-AC3.** Given an empty mise cache and data directory, when
`MISE_LOCKED=1 mise install prek` runs on macos-arm64 and on linux-x64, then
prek 0.4.11 installs and `prek --version` prints `prek 0.4.11`. Proof:
evidence.

**GH4-AC4.** Given the prek entries, when `mise lock --platform
linux-x64,macos-arm64` runs (the `tools:lock` task), then the prek entries in
`mise.lock` do not change. Proof: evidence.

**GH4-AC5.** Given a prek checksum in `mise.lock` that does not match the
download, when `MISE_LOCKED=1 mise install prek` runs from an empty cache, then
the install fails. Proof: evidence.

## Not in scope

- Moving to a newer prek. Every version tried fails the same lock-time check.
- Fixing the mise attestation check. If a later mise writes prek entries by
  itself, `mise run tools:lock` can replace these by hand entries, and
  GH4-AC1 still holds.
