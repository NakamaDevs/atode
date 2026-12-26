# Atode design

Open the repository root in [Elyx](https://elyx.design/docs/get-started/what-is-elyx).
[elyx.json](../elyx.json) points to the design files, the existing bookmark and the bundled Inter fonts.
Use [navigation.elyx](navigation.elyx) to compare the signed-in screens and token samples.
The wide boards show Saved links with tabs and Sessions with a sidebar at 1024 × 660.
The phone boards show the list and menu at 390 × 844. Settings includes the entire page.
Use [components.elyx](components.elyx) to adjust the reusable layers.
The compact popup is a proposal. These boards use synthetic content.
Compare rendered text and shadows in the target client. Font rasterization can differ.
The app owns behavior, accessible names, security checks and responsive layout.

## Edit once

1. Change [navigation.elyx](tokens/navigation.elyx) in the tokens folder. Set sizes in pixels and colors in opaque sRGB.
2. Use [the dark variant](tokens/navigation.dark.elyx) only for colors that differ. The other values inherit the base.
3. From the repository root, use Node 24 and pnpm 10.22.0.
   If mise manages pnpm, select that version for this command only.
   If your active pnpm already matches, omit `mise exec pnpm@10.22.0 --`.

```sh
mise exec pnpm@10.22.0 -- pnpm --dir tools/design install --frozen-lockfile --ignore-scripts
mise run design:sync
mise run design:check
mise run design:render
```

4. Open `build/design/index.html` locally. Choose a board and switch between Light and Dark.
   Search by token, CSS variable, Flutter name or value. Each row shows both appearances or one size.
   The viewer marks changes to its copy of the current CSS. Rerun the export to check the live sources.
   Compare the changed controls with the running app. The viewer also links each full-size image.
   `build/design/navigation-light.png` and `build/design/navigation-dark.png` show the full canvas.
5. Review and commit the source and generated changes together. Keep generated images in `build/` unless you need release evidence.

The [official CLI](https://elyx.design/docs/ai/elyx-cli) validates imports and evaluates the appearance variants locally.
The pinned, development-only CLI includes the native renderer for the host. Its launcher also depends on TypeScript.
The design workspace keeps its lockfile and dependency directory under `tools/design`.
The repository uses pnpm's seven-day release delay. No app loads the CLI, an agent, a model or an external font.

## What stays in sync

| File | Purpose |
| --- | --- |
| [Token snapshot](../tools/design/navigation.json) | Resolved values and source checksums. No local paths. |
| [Shared stylesheet](../packages/atode_web_theme/atode.css) | The generated section provides `--nav-*` variables for the web app, admin and Chrome extension. |
| [Browser breakpoint](../apps/web/lib/src/navigation_breakpoint.dart) | The web app uses the generated media query before styles load. |
| [Flutter tokens](../packages/atode_theme/lib/navigation_tokens.dart) | Use `AtodeNavigationTokens.wide` for sizes and `AtodeNavigationTokens(brightness).active` for colors. |

Both themes keep the shadcn base. The web theme tests and Flutter tests check base colors and the radius.
Changing these values requires agreement with the base theme.
`python scripts/design_tokens.py --check` verifies the snapshot, themes and browser breakpoint offline during the script tests.
`mise run design:check` also evaluates the live design with Elyx. Run it after editing a board.
Regeneration runs from design to code. Source edits belong in Elyx. A layout edit cannot change application logic.
See [the navigation spec](../docs/specs/gh-133-global-navigation.md) for the browser and keyboard checks.

## Saved iterations

A2UI is for prototype iterations only. When the owner chooses an iteration, save it in `iterations/<surface>/`.
The apps build the saved iteration by hand. No app reads it at runtime.
[iterations/navigation](iterations/navigation/README.md) is the saved navigation.

Each saved iteration has these files:

| File | Content |
| --- | --- |
| `surface.json` | The list of A2UI messages. It has synthetic data only. |
| `README.md` | The date, the choice of the owner and the issue. |
| `screenshots/` | Wide and phone widths, in light and dark. One small PNG for each view. |

### Replace a saved iteration

1. Get the choice of the owner. Record it in a GitHub issue.
2. Replace `surface.json` with the A2UI messages of the new iteration. Do not add links, accounts or other fixture data.
3. Replace the screenshots. Update the date, the choice and the issue in the `README.md` of the iteration.
   Do not keep the old files. The Git history has them.
4. Run the contract tests. For the web app, run `dart test test/navigation_contract_test.dart` in `apps/web`.
   A test fails for each app that does not match the new iteration.
5. Change each app that fails. Do not change `surface.json` to make a test pass.
6. Commit the iteration and the app changes together, so that `main` stays green.

A new app adds its own contract test. Add the iteration folder to `OUTSIDE_INPUTS` in `scripts/dart_test_all.py`
for a member of the Dart workspace. Then a change to the iteration runs the tests of that app.
