# GH-99 web search, local E2E, 2026-12-15

`e2e/scenarios/gh99_web_search_test.dart` in headless Chrome, against a
local server with 150,000 synthetic links (`seedLibrary`). 30 links have
the title "Zephyr trip" and the tag `travel`; 12 of them have the author
Ada in `customAttributes`. The run passed. `e2e-output.txt` has the output.

| Step | Time |
|---|---|
| text search "zephyr" (30 links) | 111 ms |
| text, tag, and attribute (12 links) | 136 ms |
| text search "synthetic" (each link but 30) | 1,351 ms |
| "Show more" on that search | 1,210 ms |
| open the address of a search in a new page | 1,977 ms |
| filter state: read | 166 ms |
| filter has highlights (each link) | 565 ms |
| filter has article text (no link) | 75 ms |
| filter source manual (each link) | 554 ms |
| filter saved from 2020-02-01 on | 353 ms |
| filter attribute author Ada | 75 ms |

Each step is under the limit of 3 seconds (GH99-AC16). A word that each
link holds is the slowest search: Postgres reads 149,970 matches from
`link_search_idx` and sorts them (about 0.5 s in `EXPLAIN ANALYZE`).

Not verified: the deployed server. `account.findLinks` is not deployed
yet (server freeze). The deployed check runs after the server deploy and
before the web release.

Found by this E2E, fixed before the push: Jaspr reads a `date` input as a
number, so the date fields failed. The day fields are text fields that
take `YYYY-MM-DD`.
