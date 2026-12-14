# GH-56 spec: a secret-scan rule for the manifest key

Issue: [#56](https://github.com/NakamaDevs/atode/issues/56).
Related: #53 (the fixed extension ID and its public key) and #49 (the
scope of the secret scan).

## Cause

`scripts/test_gitleaks_rule.py` puts a random middle part in the manifest
`key` and expects one gitleaks finding. Only the built-in `generic-api-key`
rule matched that field. That rule has a stopword allowlist: it drops a
finding when the secret holds a common word, in any case. With gitleaks
8.30.0 and `--log-level trace`, the three failing values of the issue give
`skipping finding: rule allowlist allowed-stopword=team`, `=file`, and
`=host`.

Measurement before the change: 16 of 1000 random keys gave no finding
(1.6%), with 16 scans at the same time on 10 CPUs. So the test failed at
random, and a different key in the manifest could pass the scan.

## Decisions

1. **A rule for the field, not a fixed test value.** The new
   `chrome-manifest-key` rule matches a `"key": "MII…"` value of at least
   100 base64 characters, also with "/" written as "\/", and its secret
   is the value. It has no stopwords and no entropy limit. A fixed test
   value would hide the gap.
2. **The allowlist stays exact.** The allowlist of the extension's own
   public key now names both rules. It still allows only that exact value.
3. **The scope stays.** `generic-api-key` and its stopwords do not change.
   The history scan still reads only the refs of #49.
4. **One finding for one key.** When both rules match a value, gitleaks
   keeps only the specific rule, so the count stays one.

## Limits

The 1.6% is the rate for the random middle part of the test. For fully
random keys the gap was larger: 200 new synthetic RSA-2048 keys from
`openssl genpkey` gave 12 misses (6%) on the old configuration and none on
the new one. The new rule does not cover a key that does not start with
"MII" (for example an EC key), a key with fewer than 103 characters, or a
key in a field with another name or in a file that is not JSON. Only
`generic-api-key` covers those, with its stopwords. Chrome needs an RSA key
in the `key` field of `manifest.json`, so these forms do not give the
extension a fixed ID.

## Criteria

```gherkin
Scenario: GH56-AC1 Find a manifest key that holds a stopword
  Given the manifest with a part of its key replaced by a value that holds the stopword team, file, or host
  When gitleaks scans it with .gitleaks.toml
  Then it reports one finding
```

Proof: `scripts/test_gitleaks_rule.py`, three fixed values.

```gherkin
Scenario: GH56-AC2 Find every other key in the manifest
  Given the manifest with a random part of its key
  When gitleaks scans it with .gitleaks.toml
  Then it reports one finding
```

Proof: `scripts/test_gitleaks_rule.py`, and a measurement of 1000 random
keys with 16 parallel scans: 1000 findings, no miss, measured again
after GH56-AC4.

```gherkin
Scenario: GH56-AC3 Allow only the public key of the extension
  Given the manifest of the extension as it is
  When gitleaks scans it, and the history scan reads the refs of #49
  Then there is no finding
```

Proof: `scripts/test_gitleaks_rule.py` and `mise run security:secrets`.

```gherkin
Scenario: GH56-AC4 Find a manifest key with escaped slashes
  Given the manifest with another key in which each "/" is written as "\/"
  When gitleaks scans it with .gitleaks.toml
  Then it reports one finding
```

Proof: `scripts/test_gitleaks_rule.py`. Before this criterion, both the old
and the first new configuration gave no finding for this form.
