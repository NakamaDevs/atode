# Project board

Atode's work is tracked in public GitHub issues and in the
[Atode project](https://github.com/orgs/NakamaDevs/projects/5) (NakamaDevs
project 5). The project is public, like the repository. This page says how the
board is set up and what people and agents must do to keep it accurate.

## Fields and milestones

- **Status** has three values: `Todo`, `In Progress`, and `Done`.
- Milestones are per component and version. Each component releases on its
  own (`server-vX.Y.Z`, `extension-vX.Y.Z`, and so on), so the board groups
  work the same way:
  - `Server v1`: the Serverpod server.
  - `Web app v1`: the Jaspr web app and the private admin site.
  - `Chrome extension v1`: the Chrome extension.
  - `Mobile app v1`: the Flutter app for iOS and Android, with the share
    extension.
  - `Desktop app v1`: the Flutter desktop app for macOS and Linux.
  - `MCP server v1`: the Dart MCP server.
  - `CLI v1`: the Dart command-line tool.
  - `Alfred workflow v1`: the Alfred workflow.
  - `Infra v1`: hosting, DNS, TLS, deploys, releases, and deployment records.
  - `Tooling and setup`: repository, build, test, and local development
    tooling. It is not a released component.
- The next version of a component gets a new milestone, such as `Server v2`.
- `component:*` labels mark every component that an issue touches:
  `component:server`, `component:web`, `component:extension`,
  `component:mobile`, `component:desktop`, `component:mcp`, `component:cli`,
  `component:alfred`, `component:infra`, and `component:tooling`. An issue
  can have more than one.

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

1. When you start an issue, assign it to `hectorddmx`
   (`gh issue edit N --add-assignee hectorddmx`) and set its Status to
   `In Progress`. An issue that nobody works on stays unassigned. If you stop
   work without finishing, remove the assignee.

   Set the Status with:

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
3. Give every new issue the milestone of its main component and a
   `component:*` label for each component it touches. The board adds the
   issue by itself.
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
