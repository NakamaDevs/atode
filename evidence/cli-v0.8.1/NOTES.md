## Evidence

The GoodLinks import goes on when GoodLinks gives no answer for the
article text of one link
([#41](https://github.com/NakamaDevs/atode/issues/41), spec
`docs/specs/gh-41-goodlinks-full-data.md`, Decision 14, GH41-AC49).

The real import with 0.8.0 stopped two times on page 57 of 143 with
`goodlinks_failed`. A read-only check found the cause: for one link,
`goodlinks link content <id> --auto-download false` ended with exit code 1
and "Unable to reach the GoodLinks API" after about 61 s on every try, in
the Markdown format and in the HTML format. A `link search` right after
that got an answer in about 1 s. No other subcommand ran, and each
`link content` call had `--auto-download false`.

Now a `link content` request has 3 tries. Then the link and its GoodLinks
data are stored with no article, `articles.unavailable` counts the link,
and `skippedIds` has it with the reason `article-unavailable`. Three such
links in a row stop the import, because then GoodLinks is down.

| Check | Result | File |
|---|---|---|
| GH41-AC49, two tests with a synthetic library: one link with no article answer is stored with its data and no article; three in a row stop the import | Passed | `gh41-ac49-tests.txt` |
| All CLI tests (`dart test` in `packages/atode_cli`) | 365 passed, 2 skipped | none |
| `scripts/test_goodlinks_run_evidence.py`, with the new row of the links with no article answer | 5 passed | none |

Known limits:

- The tests of GH41-AC49 were written first and failed before the change.
- The cause inside GoodLinks is not known. The import cannot tell a link
  that GoodLinks cannot read from a short outage of GoodLinks that ends
  before the third try fails. Such a link gets no article in this run. A
  later import with `--restart` reads it again.
- The real run goes on from the checkpoint of 0.8.0 with this version. Its
  own evidence is in `goodlinks-run.md` when the run ends.

Release state: cli 0.8.1 was not released. Release run 50387931442
stopped at the 7-day quarantine of the runner image, with no tag and no
release. The real run used a local build of 0.8.1 for pages 57 to 143.
cli 0.8.2 was not released either. cli 0.9.0 (2026-12-23) has the
changes of both (see `../cli-v0.9.0/NOTES.md`).
