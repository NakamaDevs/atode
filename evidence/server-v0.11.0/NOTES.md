## Evidence

This release serves the new look of the web app (web-v0.4.0) and the
admin site (admin-v0.2.0), and styles the sign-in pages of the hand-off
with the same theme ([#65](https://github.com/NakamaDevs/atode/issues/65)).

- The CSP adds `font-src 'self'` for the bundled Inter. The rest of the
  policy does not change, and `connect-src` stays `'self'`.
- `.ttf` files answer as `font/ttf`.
- Each file of the web app and the admin site has a strong `ETag` (the
  SHA-256 of its bytes). A matching `If-None-Match` gets `304`, so a
  second page load does not download the fonts again.
- Without the web app files, the sign-in pages keep clear buttons with
  system colors.

**Email recovery is included but turned off.** This version still holds
[#55](https://github.com/NakamaDevs/atode/issues/55) with email off until
the owner validates it. Smoke shows `recovery email is off ... (503)`.

| Check | Result | File |
|---|---|---|
| `mise run deploy` of `743fe3a`: image `0.11.0-743fe3afb0e7` on `https://atode.nakamadevs.com`, GitHub deployment 8537121922 | deployed | `deploy-output.txt` |
| `mise run smoke`, with the new CSP and `the web app serves Inter as font/ttf (200)` | passed | `smoke-output.txt` |
| `mise run e2e:deployed` | 20 passed, 19 skipped | `e2e-deployed-output.txt` |
| Production: `/atode.css` again with its `ETag` in `If-None-Match` | 304 | checked with `curl` |
| GH65-AC4 to AC6: integration and unit tests (`web_app_http_test.dart`, `web_files_test.dart`, `sign_in_pages_test.dart`) | passed in `mise run verify` | — |
| Local E2E (`mise run e2e`) | 67 passed, 2 skipped | `e2e-output.txt` |
| The sign-in page before and after, light and dark | 2 images each | `before-sign-in-*.png`, `after-sign-in-*.png` |
