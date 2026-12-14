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

The popup and the options page now follow the dark setting of the system
too. Before this release they had one light look. Inter is in the
extension, so the zip is about 1 MB larger.

| Check | Result | File |
|---|---|---|
| GH65-AC7: the build has `atode.css` and the three Inter files, and the check fails without them (`scripts/test_extension_build.py`) | passed in `mise run verify` | — |
| GH65-AC7: the permissions are those of 0.9.0, with no host permission, no CSP key, and no web accessible resource | passed | — |
| Local E2E (`mise run e2e`), no selector changed | 67 passed, 2 skipped | `e2e-output.txt` |
| Before and after: the popup and the options page, light and dark | 9 images each | `before-extension-*.png`, `after-extension-*.png` |

The popup images are the popup page at its width in a tab: headless
Chrome cannot open the toolbar popup.
