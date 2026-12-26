# Atode E2E

Local end-to-end checks. They run with `mise run e2e`, never in `verify` or
CI. The checks live in `scenarios/`, not `test/`, so the workspace test runner
skips them.

`mise run e2e` builds the extension, installs it in the local Google Chrome
with `puppeteer` 3.29.0, and writes the output to `build/evidence/`. Set
`CHROME_EXECUTABLE` to use another Chrome.

The M5 sync checks also need Docker (OrbStack on macOS). `mise run e2e` runs
`mise run server:db:up` first. Then `lib/atode_server_harness.dart` starts the
real Serverpod server (`packages/atode_server`, development run mode) on a
free port, against its own new database and with a random token. It drops
the database at the end.

Parallel runs are safe: two worktrees can run `mise run e2e` at the same time
(#37). Each harness creates a database named `atode_e2e_<pid>_<hex>`, where
`<pid>` is the process ID of its `dart test` process. A run that gets
`SIGKILL` cannot drop its database. So each local `setUp` first drops the
`atode_e2e_<pid>_<hex>` databases whose process no longer exists. It drops no
other database. The old fixed `atode_e2e` database stays until someone drops
it by hand:
`docker exec atode-postgres dropdb --username postgres --if-exists atode_e2e`.

The M8 sign-in check (`scenarios/m8_sign_in_test.dart`) starts its own local
server with `lib/stub_github.dart` in place of GitHub. Real GitHub sign-in
cannot be automated, so a browser signs in through the stub: the owner gets
the session cookie, and a user who is not on the allowlist gets "not
invited". A deployed run skips it; the owner signs in by hand there.

The CLI check (`scenarios/gh34_cli_test.dart`, GH34-AC23) compiles the
`atode` binary and runs it against the local server with synthetic links
under `https://atode-e2e.example/`. It syncs 10,000 of them to measure the
search time. On macOS, `atode login` puts the run's random token in the
login Keychain under a profile named `e2e-<hex>`, and `atode logout`
removes it at the end. Only the `atode` binary reads that entry: when
another program reads it, macOS asks for the login password, and that
prompt blocks the run. A deployed run skips this check.

The GoodLinks import check (`scenarios/gh39_goodlinks_import_test.dart`,
GH39-AC42) compiles `atode` and the fake `goodlinks` of the CLI package,
which serves 1,000 synthetic links. It never starts the real GoodLinks:
each command gets `--goodlinks-bin` with the path of the fake. It starts
its server with a link limit of 150, sees the import stop there, starts
the server again with a higher limit, and sees the import go on. A
deployed run skips this check.

The Alfred workflow check (`scenarios/gh28_alfred_workflow_test.dart`,
GH28-AC10) builds the workflow file, unpacks it, and runs its `atode.sh`
with the compiled `atode` binary, as Alfred does. It starts no Alfred, no
browser, and no dialog: a fake `osascript` gives the pasted token and the
frontmost tab. On macOS the token is in the login Keychain under a profile
name made for the run, and the logout of the workflow deletes it. A
deployed run skips this check.

The desktop app check (`scenarios/gh30_desktop_test.dart`, GH30-AC15) runs
only from `mise run desktop:e2e` on an Apple Silicon Mac; `mise run e2e`
skips it. It builds the app, then runs `flutter test integration_test -d
macos` against the local server: the app signs in with a token, saves three
synthetic links, marks one read, archives one, syncs, turns the MCP switch
off, and signs out. Then the check reads the server, and runs the `atode`
binary of the release build: `atode mcp serve` stops with `mcp_off`, and
after the switch is on, `search_links` finds a link of the app. The app and
the binary keep their tokens in the login Keychain under profile names of
the run, and both sign out at the end. The output goes to
`build/evidence/desktop-e2e-output.txt`, and the screenshots to
`build/evidence/desktop/`.

The M10 web app check (`scenarios/m10_web_app_test.dart`) uses the same stub.
It needs `mise run web:build` first; `mise run e2e` does that. In Chrome it
signs in, sees a saved link, adds a device, copies its token, rotates and
revokes the token, checks that the old tokens get 401, and signs out. It saves three screenshots
to `build/evidence/`, with the token blurred. A deployed run skips it.

The web demo check (`scenarios/gh147_web_demo_test.dart`) needs
`mise run web:demo` first, and no Atode server. It serves the bundle under
`/projects/atode/demo/` and fails when the browser asks for a file outside it.

`mise run e2e:deployed` runs the same checks against the deployed server
(`https://atode.nakamadevs.com`, #31; ssh to the VM `atode-hdd.exe.xyz`).
It runs in a test account, never in the account of a person (GH-61): an app
that syncs with the account of the run gets its links. The script makes the
account `atode-e2e-deployed` with one client and a random token, with `psql`
over ssh, and sets `ATODE_E2E_SERVER_URL`, `ATODE_E2E_TOKEN`, and
`ATODE_E2E_SSH_HOST`. The account has no GitHub user, so nobody can sign in
to it. The harness refuses a token of any other account before a scenario
saves a link. It then stops and starts the deployed `server` service for the
offline check, so the API is down for a few seconds. At the end it deletes
the links the run saved, under `http://127.0.0.1:<page port>/`, and fails
when another account has a link under that root. The script then deletes the
test account, also after a failure. Do not run two deployed runs at the same
time: the account id is fixed. The output goes to
`build/evidence/e2e-deployed-output.txt`, with the token redacted. The run
still needs the local Chrome and Docker, like `mise run e2e`. See
[the deployment guide](../docs/deployment.md).

The MCP check (`scenarios/gh29_mcp_test.dart`, GH29-AC7 and GH29-AC10)
compiles the `atode` binary, starts `atode mcp serve`, and calls its tools
with a `dart_mcp` client. The local server and the extension popup must then
have the link that `save_link` saved. `tool/claude_code_mcp_check.dart` does
the same with the real Claude Code; it is a manual check, because it uses the
Claude account of the person. See [the MCP guide](../docs/mcp.md).

The sign-in check (`scenarios/gh53_sign_in_test.dart`, GH53-AC33, GH53-AC34,
and GH34-AC18) uses the virtual authenticator of Chrome, so no passkey
prompt shows on a screen. A new person opens an invite from the admin site,
makes a passkey, and signs in. The extension signs in through its sign-in
window, with the passkey and with the stub GitHub, and sign-out revokes the
device. The `atode` CLI signs in with `login --no-browser`; this part runs
on macOS only, with the login Keychain under a profile name of its own. The
accounts are synthetic. No screenshot holds an invite link, a recovery
code, or a token.

The device session check (`scenarios/gh54_device_session_test.dart`,
GH54-AC43 to AC45) makes its own devices and synthetic tokens, and gives the
server only their hashes. It shows the trade of a pasted token, the
rotation, reuse detection, a silent refresh in the CLI and in the extension,
the 30-day idle rule, a revoke through the web app's call, the trade of a
token that an earlier extension stored, and that the server's own token is
not traded. It moves time by changing the times of rows in its own
database, so it runs against a local server only. The CLI part needs the
macOS Keychain. The last test fails when an output or the server log holds
a token.

`mise run screenshots` makes the screenshot gallery in `docs/screenshots/`
(#46, #66). It runs `capture/screenshots_test.dart`, which is not a check: it
drives the extension, the web app, and the admin site through each state of
`lib/screenshot_list.dart`, against a local server with synthetic data, and
takes an image of each. It refuses a page whose text names a host that is not
a placeholder, a token, or an IP address. It never uses a deployed server.
Read each image before you commit it.

The desktop app and the mobile app are Flutter apps. The two tests in
`capture/flutter/` draw their screens to PNG files with no window and no
device, and they write the text of each screen. They are not part of this
package: the script runs each of them with `flutter test` in the folder of
its app. The capture then checks their text in the same way. The script
stops when the checkout has local changes, because the gallery page names
the commit of its images.

`mise run acceptance:sentry-local` (#36) runs `acceptance/sentry_local_test.dart`.
It is not a scenario, so `mise run e2e` does not run it. It starts the pinned
`sentry local` on 127.0.0.1:8969, a development server, and headless Chrome
with `build/extension-dev`. It forces one error in the server, the web app,
the extension's service worker, and its popup, and waits for each event.
Port 8969 must be free. See [docs/local-debugging.md](../docs/local-debugging.md).
