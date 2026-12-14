# atode_web_theme

`atode.css` is the theme of the web pages of Atode (#65): the web app, the
admin site, the pages of the Chrome extension, and the sign-in pages of the
server. It is the theme of the Flutter apps (#60, `packages/atode_theme`)
as shadcn/ui CSS. The spec is
[docs/specs/gh-65-shadcn-web-look.md](../../docs/specs/gh-65-shadcn-web-look.md).

This folder is not a Dart package. The builds copy `atode.css`, and three
Inter files and `OFL.txt` from `packages/atode_theme/fonts/`, next to the
pages:

- `scripts/web-theme-copy.sh`, for `scripts/web-build.sh` and
  `scripts/admin-build.sh`
- `copy_theme` in `scripts/extension_build.py`

Each page links `atode.css` first, then a layout sheet of its own. A layout
sheet uses only the variables of `atode.css`: no color and no font.
`scripts/test_web_theme.py` checks this.
