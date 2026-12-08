# Project board

Atode's work is tracked in public GitHub issues and in the
[Atode project](https://github.com/orgs/NakamaDevs/projects/5) (NakamaDevs
project 5). The project is public, like the repository. This page says how the
board is set up and what people and agents must do to keep it accurate.

## Fields and milestones

- **Status** has three values: `Todo`, `In Progress`, and `Done`.
- Every issue belongs to a milestone:
  - `v1: Chrome extension and server` (milestone 1): the first working
    version, with the server, the Chrome extension, the web app, and the admin
    site.
  - `v2: Mobile app` (milestone 2): the Flutter app for iOS and Android, with
    the share extension.
  - `v3: Desktop app` (milestone 3): the Flutter desktop app for macOS and
    Linux, which can host the local MCP server.
  - `v4: MCP server` (milestone 4): the Dart MCP server, local and remote.
  - `v5: CLI` (milestone 5): the Dart command-line tool, including import.
  - `v6: Alfred workflow` (milestone 6): save and search links from Alfred.

## Views and charts

The views are `List` (table), `Board` (columns by Status), and `View 3`
(roadmap).

Insights has these charts:

| Chart | Setup | Use it to see |
| --- | --- | --- |
| Burn up (default) | All issues over time | Work added against work closed |
| Status by milestone | Stacked column. X-axis: Milestone. Group by: Status. Y-axis: count of items. | How much of each milestone is to do, in progress, and done |

The charts are only as accurate as the Status field. Keep it current with the
rules below.

## Automations

These project workflows are on:

| Workflow | What it does |
| --- | --- |
| Auto-add to project | Adds every open issue and pull request in `NakamaDevs/atode` (filter `is:issue,pr is:open`) |
| Item added to project | Sets Status to `Todo` |
| Item closed | Sets Status to `Done` |
| Item reopened | Sets Status to `Todo` |
| Auto-close issue | Closes the issue when Status is set to `Done` |
| Auto-add sub-issues to project | Adds sub-issues of items on the board |
| Pull request linked to issue, Pull request merged | Pull request triggers. Atode does not use pull requests, so they do not run. |

These are off: Auto-archive items (the board is small), Code changes requested
and Code review approved (they need pull requests), and Sync with issue status.

GitHub has no trigger that sets `In Progress` without a pull request. People
and agents set it by hand.

## Rules for people and agents

1. When you start an issue, set its Status to `In Progress`:

   ```sh
   gh project item-edit \
     --project-id PVT_kwDOC3u-Dc4Bu92j \
     --field-id PVTSSF_lADOC3u-Dc4Bu92jzhs_3go \
     --single-select-option-id 47fc9ee4 \
     --id "$(gh project item-list 5 --owner NakamaDevs --limit 200 --format json \
       --jq '.items[] | select(.content.number == N) | .id')"
   ```

   Replace `N` with the issue number. The IDs are those of project 5, its
   Status field, and the `In Progress` option.

2. Close the issue with `Fixes #N` in the commit body. The issue closes when
   the commit reaches `main`, and the board moves it to `Done`.
3. Give every new issue a milestone. The board adds the issue by itself.
   `gh project item-add 5 --owner NakamaDevs --url <issue-url>` is still safe
   if you want to be sure.
4. Do not set `Done` before the issue's "Done when" list is met. Setting
   `Done` closes the issue.

`gh` needs the `project` scope for these commands:
`gh auth refresh -h github.com -s project`.

## Change the setup

Charts and automations have no API. Change them in the project's
[Insights](https://github.com/orgs/NakamaDevs/projects/5/insights) and
[Workflows](https://github.com/orgs/NakamaDevs/projects/5/workflows) pages,
then update this page in the same change.
