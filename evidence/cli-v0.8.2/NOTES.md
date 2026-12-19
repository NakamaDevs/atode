## Evidence

Two changes to the GoodLinks import
([#41](https://github.com/NakamaDevs/atode/issues/41), spec
`docs/specs/gh-41-goodlinks-full-data.md`, GH41-AC50 and GH41-AC51).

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

### --skip-stored-articles (GH41-AC51)

The option is off by default. A run with it reads the normalized URLs of
the stored articles from `article.digests`, which gives no text. Then it
does not read the article of those links from GoodLinks, and the server
keeps the stored text. `articles.skippedStored` counts these links. The
option with `--dry-run` or `--no-articles` is a usage error.

| Check | Result | File |
|---|---|---|
| GH41-AC50, a synthetic library where `--added-after` alone leaves out 4 seconds: every link is read one time, and each request with `--added-after` has `--added-before` | Passed | `gh41-ac50-tests.txt` |
| GH41-AC51, three tests: the skip, the default with no skip, and the usage errors | Passed | `gh41-ac51-tests.txt` |
| All CLI tests (`dart test` in `packages/atode_cli`), after the rebase on `0d7b36de` | 374 passed, 2 skipped | none |

Known limits:

- The tests of GH41-AC50 and GH41-AC51 were written first and failed
  before the change. Two of the three GH41-AC51 tests passed before the
  change, as checks of the default and of an unknown option.
- A run with `--skip-stored-articles` does not compare a skipped text with
  GoodLinks. If GoodLinks changed the cached text after the first import,
  the server keeps the older text.
- The cause inside GoodLinks of the left-out seconds is not known. The fix
  does not depend on it: both limits gave each link in every check.
- cli 0.8.1 was not released. Its release run 50387931442 stopped at the
  7-day quarantine of the runner image. 0.8.1 stays a local build for the
  real run, and 0.8.2 replaces it in the release.
