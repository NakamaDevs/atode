## Evidence

Two changes to the GoodLinks import
([#41](https://github.com/NakamaDevs/atode/issues/41), spec
`docs/specs/gh-41-goodlinks-full-data.md`, GH41-AC50 and GH41-AC52).

### The import reads each link (GH41-AC50)

GoodLinks 4.1.2 can leave out whole seconds of links when a `link search`
request has `--added-after` and no `--added-before`. On the owner's
library, the pager of 0.8.0 and 0.8.1 read 142,025 of 148,481 links and
gave no warning. One bulk save put 7,753 links into 5 seconds, and 6,337
of them were left out. Another 119 links in 118 other seconds were left
out too. Now each request with `--added-after` also sends
`--added-before 2100-01-01T00:00:00Z`.

A read-only pager run with the change read 148,481 links, the count that
the GoodLinks app shows. A month-by-month list with both limits gave the
same IDs, apart from 2 links saved at 1970-01-01T00:00:00Z. Each ID of the
old pager is in the new result. The checks used only `link search`.

### --articles-for-new-links (GH41-AC52)

The option is off by default. At the start of an import, it reads the
normalized URLs of the live links with `link.changes` and
`omit: ['goodlinks']`. Then it reads the article only of a link that the
server did not have. It keeps the hashes of the known links, with no URL,
in `import/goodlinks-known.json` until the import finishes. So a run that
goes on after a stop still reads the articles of the links that the
stopped run saved with no article. `articles.skippedKnown` counts the
other links. The option with `--dry-run` or `--no-articles` is a usage
error.

| Check | Result | File |
|---|---|---|
| GH41-AC50, a synthetic library where `--added-after` alone leaves out 4 seconds: every link is read one time, and each request with `--added-after` has `--added-before` | Passed | `gh41-ac50-tests.txt` |
| GH41-AC52, five tests: the articles of new links only, the run that goes on after a stop, the default, and the usage errors | Passed | `gh41-ac52-tests.txt` |
| All CLI tests (`dart test` in `packages/atode_cli`) | 376 passed, 2 skipped | none |

Known limits:

- The test of GH41-AC50 was written first and failed before the change.
  The GH41-AC52 tests were written first; before the change they did not
  compile. A second check made a resumed run read the known links from
  the server again: the test of the run that goes on then failed, because
  a link saved with no article got no article.
- A run with `--articles-for-new-links` does not ask GoodLinks again for a
  known link. A link with no cached article at the first import, and a
  stored article that GoodLinks changed later, stay as they are.
- The cause inside GoodLinks of the left-out seconds is not known. The fix
  does not depend on it: both limits gave each link in every check.
- cli 0.8.1 was not released. Its release run 50387931442 stopped at the
  7-day quarantine of the runner image. 0.8.1 stays a local build for the
  real run.
- cli 0.8.2 was not released either. cli 0.9.0 (2026-12-23) has the
  changes of 0.8.1 and 0.8.2, see `../cli-v0.9.0/NOTES.md`.
