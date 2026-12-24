# Project board

Atode's work is tracked in public GitHub issues and in the
[Atode project](https://github.com/orgs/NakamaDevs/projects/5) (NakamaDevs
project 5). The project is public, like the repository. This page says how the
board is set up and what people and agents must do to keep it accurate.

## Fields and milestones

- **Status** shows where each issue is, and why it waits. See
  [Status values](#status-values).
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

## Status values

The owner asked for these values on 2026-12-23, so that the board shows where
work stops. Most values come from the reasons for a wait in past issue
comments. Use the value that names the wait. Use `Blocked` only when no other
value fits.

| Status | Option ID | Use it when |
|---|---|---|
| `Todo` | `f75ad846` | This item hasn't been started |
| `Needs spec` | `dd6884c9` | The work cannot start until a spec or a research note exists. |
| `In Progress` | `47fc9ee4` | This is actively being worked on |
| `In review` | `d626fc8a` | The work is done on a branch. The coordinator or a reviewer checks it before the push. |
| `Push queue` | `f9d98475` | The commits are ready. They wait for the verify lock or the coordinator push to main. |
| `Automated testing` | `f543600a` | A CI run, an E2E run or a load test runs now. |
| `Manual testing` | `031da856` | A person must test the change in the real app, on a real device or in a browser. |
| `Awaiting release` | `13dadbb4` | The code is on main. It waits for a release of its component. |
| `Awaiting deploy` | `c30ed9b9` | The release exists. The server deploy has not run yet. |
| `In QA` | `e3e383ed` | Released or deployed. The acceptance check on the real system is not done yet. |
| `Approval process` | `48f17e24` | An outside review: Chrome Web Store, App Store, TestFlight, Google Play. |
| `Awaiting decision` | `f5fde4ef` | The owner must decide something. The last comment names the decision. |
| `Account setup` | `7a49ee5d` | The owner must create or configure an account or a service: Apple, Google, Cloudflare, a domain. |
| `Budget approval` | `6aeb3661` | The work needs money. The owner must approve the amount. |
| `Deploy hold` | `5667b692` | The code is ready, but a deploy hold stops the deploy. |
| `Waiting on issue` | `dc895473` | Another issue or project must finish first. The last comment names it. |
| `Testing block` | `89ad0197` | A test fails, or the test setup cannot run. |
| `Machine block` | `33cfa79d` | The work needs a machine or a device that is not available, for example a Windows PC or a phone. |
| `Runner block` | `22d9d193` | A CI runner or its image is not available, or does not pass a rule such as the 7-day image age. |
| `Quarantine` | `06008b11` | A package, action or tool is younger than the 7-day supply-chain quarantine. |
| `Credential lock` | `f5cf8de3` | 1Password or the SSH agent is locked, so agents cannot sign, push or read secrets. |
| `Permission block` | `500e429f` | A permission prompt, a GitHub setting or a classifier refused an action. The owner must act. |
| `Blocked` | `db606990` | Blocked for a reason that no other status covers. The last comment says why. |
| `Stale` | `be9f6613` | Was started, has no activity for 7 days or more, and nobody works on it. Not blocked. |
| `Done` | `98236657` | This has been completed |

`Stale` and every wait status (from `Push queue` to `Blocked` in the table)
need a last comment on the issue. The comment starts with
`**Blocked, <date>. Waits on: <who or what>.**` (or `**Stale, <date>.**`). It
says what the issue waits on and gives the next step. Remove the assignee
while the issue waits.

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
   Status field, and the `In Progress` option. For another status, use its
   option ID from [Status values](#status-values).

2. When the work stops and waits, set the status that names the wait. Add
   the last comment of [Status values](#status-values), and remove the
   assignee. When an In Progress issue has no activity for 7 days, and
   nothing blocks it, set `Stale`.
3. Close the issue with `Fixes #N` in the commit body. The issue closes when
   the commit reaches `main`, and the board moves it to `Done`.
4. Give every new issue the milestone of its main component and a
   `component:*` label for each component it touches. The board adds the
   issue by itself.
   `gh project item-add 5 --owner NakamaDevs --url <issue-url>` is still safe
   if you want to be sure.
5. Do not set `Done` before the issue's "Done when" list is met. Setting
   `Done` closes the issue.

`gh` needs the `project` scope for these commands:
`gh auth refresh -h github.com -s project`.

## Change the setup

Charts and automations have no API. Change them in the project's
[Insights](https://github.com/orgs/NakamaDevs/projects/5/insights) and
[Workflows](https://github.com/orgs/NakamaDevs/projects/5/workflows) pages,
then update this page in the same change.
