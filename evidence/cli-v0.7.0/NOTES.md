## Evidence

This release keeps all GoodLinks data in an import
([#41](https://github.com/NakamaDevs/atode/issues/41)).
`atode import goodlinks` puts every field of each GoodLinks link and its
highlights into the `goodlinks` namespace of `customAttributes`. It reads
highlights with `highlight search`, a read-only command. It never changes
a link that the account already holds. It needs server 0.13.0 or later
(`link.putAttributes`). The release also has `atode delete` for archived
links ([#69](https://github.com/NakamaDevs/atode/issues/69)) and
`customAttributes` in `atode list --json`. The spec is
`docs/specs/gh-41-goodlinks-full-data.md`.

| Check | Result | File |
|---|---|---|
| Local E2E (`mise run e2e`, commit b332642, local server, headless Chrome, synthetic data). The GoodLinks import E2E checks on a real server that all 995 synthetic links hold every GoodLinks field and their 29 highlights in the `goodlinks` namespace, and that GoodLinks got only `link search` and `highlight search` | 68 passed, 2 skipped | `e2e-output.txt` |

The CLI tests prove the rules one by one: 313 tests passed, with the
GH41 tests in `test/import/goodlinks/goodlinks_import_test.dart` and
`test/cli/import_goodlinks_test.dart`. `mise run verify` passed on main.

Known limits:

- The import does not keep the article text yet. A later change adds it,
  with its own table.
- A GoodLinks link whose URL is not `http` or `https` has no Atode link,
  so its GoodLinks data is not kept.
- Each client keeps the namespace values in its local copy. See #76 for
  the size limit of the Chrome extension.
