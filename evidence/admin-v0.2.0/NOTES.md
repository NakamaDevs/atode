## Evidence

The look comes from one stylesheet, `packages/atode_web_theme/atode.css`
([#65](https://github.com/NakamaDevs/atode/issues/65), spec
`docs/specs/gh-65-shadcn-web-look.md`): the theme of the Flutter apps
(#60) as shadcn/ui CSS. Zinc with the cyan accent, radius 5.8 px, Inter,
and the luma style, in light and dark. The dark theme follows the system
setting. Inter is bundled; no page loads a file from another host. The
spec compares `shadcn_jaspr` 0.4.3 with this stylesheet and records why it
chose the stylesheet: no new dependency, no Tailwind tool, and one file for
every surface. The behavior and the test selectors do not change.

The images are headless captures of `mise run screenshots` on a local
server with synthetic data. `before-*.png` is main before the change
(`d3a1e3e`), `after-*.png` is the release. Each image was read before
the commit.

| Check | Result | File |
|---|---|---|
| GH65-AC2, AC3 for the admin build (`scripts/test_admin_build.py`, `test_web_theme.py`) | passed in `mise run verify` | — |
| Local E2E (`mise run e2e`), with GH13-AC14 to AC16 on the admin site | 67 passed, 2 skipped | `e2e-output.txt` |
| Deployed in server image `0.11.0-743fe3afb0e7` on the admin port | deployed; smoke passed | `evidence/server-v0.11.0/` |
| Before and after, light and dark | 2 images each | `before-admin-*.png`, `after-admin-*.png` |

Not checked: the deployed admin site in a browser. It needs the owner's
exe.dev and GitHub sign-in.
