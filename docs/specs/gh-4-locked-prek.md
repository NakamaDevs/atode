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

```gherkin
Scenario: GH4-AC1 Lock every pinned tool
  Given mise.toml defines [tools] and lockfile_platforms
  When I compare the tools with mise.lock
  Then each pinned version has an entry with a url and sha256: checksum per platform
```

Proof: script test.

```gherkin
Scenario: GH4-AC2 Match the published prek archives
  Given mise.lock has a prek entry for each platform
  When I compare each url and checksum with the release
  Then the URLs use https://github.com/j178/prek/releases/download/v0.4.11/ and these archives
    | Platform    | Archive                              |
    | linux-x64   | prek-x86_64-unknown-linux-gnu.tar.gz |
    | macos-arm64 | prek-aarch64-apple-darwin.tar.gz     |
  And each checksum matches the archive's published .sha256 file
```

The archive URLs are `https://github.com/j178/prek/releases/download/v0.4.11/prek-x86_64-unknown-linux-gnu.tar.gz`
and `.../prek-aarch64-apple-darwin.tar.gz`.

Proof: script test for the URLs; evidence for the checksums (`gh release
download` and `shasum -a 256`, and `gh attestation verify`).

```gherkin
Scenario: GH4-AC3 Install prek from the lock on both platforms
  Given the mise cache and data directory are empty on macos-arm64 and linux-x64
  When I run MISE_LOCKED=1 mise install prek on both platforms
  Then each installs prek 0.4.11 and prek --version prints "prek 0.4.11"
```

Proof: evidence.

```gherkin
Scenario: GH4-AC4 Keep prek entries during relocking
  Given mise.lock contains the prek entries
  When the tools:lock task runs mise lock --platform linux-x64,macos-arm64
  Then the prek entries stay unchanged
```

Proof: evidence.

```gherkin
Scenario: GH4-AC5 Reject an archive with a different checksum
  Given the mise.lock checksum differs from the prek download and the cache is empty
  When I run MISE_LOCKED=1 mise install prek
  Then installation fails
```

Proof: evidence.

## Not in scope

- Moving to a newer prek. Every version tried fails the same lock-time check.
- Fixing the mise attestation check. If a later mise writes prek entries by
  itself, `mise run tools:lock` can replace these by hand entries, and
  GH4-AC1 still holds.
