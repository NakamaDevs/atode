# GH-123 spec: show the use of each permission in the built extension

Issue: [#123](https://github.com/NakamaDevs/atode/issues/123). Component:
`chrome-extension`. Related: [gh-84-chrome-web-store.md](gh-84-chrome-web-store.md)
and [gh-109-tab-sessions.md](gh-109-tab-sessions.md) (the `tabs` permission).

## Cause

The Chrome Web Store rejected version 0.14.0 on 2026-12-22. The reason was
"requesting but not using" `storage`, `alarms`, and `tabs`. The extension
uses all three. But the Dart code got each API with `getProperty` and a name
that it made at run time. So the built JavaScript had no `chrome.storage`,
`chrome.alarms`, or `chrome.tabs` text, and a static review could not find
the use.

## Decisions

1. **One static binding for each Chrome function.** Each binding is an
   external function with the full name, such as
   `@JS('chrome.tabs.query')`. dart2js writes that name in the output. The
   code computes each argument before the call. If not, dart2js can write
   `o=v.G.chrome.tabs` and later `o.query(...)`.
2. **`local` and `session` have their own bindings.** The area is not a
   value in the name, so `chrome.storage.local.get` is in the output.
3. **The build check finds a missing call.** `check_build` in
   `scripts/extension_build.py` reads the permissions of the built manifest.
   It needs a `chrome.<api>...(` call in a built script for each one. The
   check runs in `extension:build`, `extension:zip`, and the release.
4. **The behavior and the permissions do not change.**

## Limits

The check needs one call for each permission, not each call that the code
makes. It shows that the text of a call is in the output. It does not show
that the Store accepts the item. `mise run verify` does not build the
extension, so it runs only the tests of the check.

## Criteria

```gherkin
Scenario: GH123-AC1 Show each permission in the built JavaScript
  Given the permissions in web/manifest.json
  When I run mise run extension:build
  Then the built JavaScript has a static chrome call for each permission
```

Proof: `mise run extension:build`, which runs the check on the real output.

```gherkin
Scenario: GH123-AC2 Refuse a build that hides the use of a permission
  Given a build with no static chrome call for one permission of its manifest
  When the build check runs
  Then it fails and names that permission
```

Proof: `scripts/test_extension_build.py`.

```gherkin
Scenario: GH123-AC3 Keep the behavior and the permission list
  Given the extension with static bindings
  When the extension tests run
  Then they pass with the same permission list
```

Proof: `apps/chrome_extension/test/` and `scripts/test_extension_build.py`.
