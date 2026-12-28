# GH-132 spec: close the policy gaps behind the Enhanced Safe Browsing check

Issue: [#132](https://github.com/NakamaDevs/atode/issues/132). Component:
`chrome-extension`. Related: #84
([gh-84-chrome-web-store.md](gh-84-chrome-web-store.md)) and #123
([gh-123-static-permission-use.md](gh-123-static-permission-use.md)). The
facts, the policy matrix, and the open questions are in the
[investigation](../research/2026-12-24-enhanced-safe-browsing-trust.md).

## Problem

Chrome says that the Store item is "not trusted by Enhanced Safe Browsing".
Chrome gives no reason. This spec does not claim that a gap below is the
reason, or that a fix clears the warning. Each gap is a difference between a
Store policy and the shipped 0.15.0. Each gap is also in 0.16.0, which the
Store published on 2026-12-28.

1. **Disclosure at the sign-in.** The options page says that saved links go
   to the server. It does not name the titles, the search words, the device
   name, or the installation ID. It has no link to the privacy policy.
   The [User Data FAQ](https://developer.chrome.com/docs/webstore/program-policies/user-data-faq)
   (question 10) asks for a disclosure in the product, and for an action that
   agrees to it.
2. **Plain `http`.** The extension accepts an `http` server on any host. It
   then sends the links and the tokens with no encryption. The CLI refuses
   this (`checkServerUrl`).
3. **The privacy policy and the popup.** The policy lists each time that the
   extension reads a tab. Since 0.15.0 (#101) the popup also asks for the
   active tab when it opens. The policy does not say so. It also does not
   name the version of the extension, which each read sends, and a sign-in
   that is not finished, which stays in `chrome.storage.session`.
4. **The data-use draft.** `privacy-practices.md` answers "No" for Location
   and Website content. The live listing says that Atode handles both. The
   Store defines Location with "IP address" and Website content with
   "hyperlinks", so the live answers agree with the code and the policy.

## Decisions

1. **The disclosure is on the options page, above "Sign in".** It is always
   visible, and it is not only a link. Each sign-in path is on this page.
   "Sign in" keeps its name. The last paragraph of the disclosure says that
   "Sign in", or "Save" with a token, agrees to it. The policy covers only
   the default server, so the disclosure says that too.
2. **No new consent for a person who is signed in.** The data practice does
   not change.
3. **A new sign-in needs `https`.** Plain `http` is only for `localhost`,
   `127.0.0.1`, and `[::1]`, as in the CLI. The options page and the worker
   both check, because the worker owns each write.
4. **A stored `http` sign-in keeps its work.** An update must not sign a
   person out or stop the saves that wait. The rule applies to the next
   sign-in or token.
5. **The rule is in the extension only.** The mobile app also uses
   `SyncSettings.parseServerUrl`. Its behavior does not change here.
6. **The permissions do not change.** Each of the five has a use in 0.16.0.

## Out of scope

- The Store dashboard, a Store submission, a release, and a server deploy.
- A message to Google.
- `ATODE_EXTENSION_IDS` of the self-hosting files.

## Acceptance criteria

```gherkin
Scenario: GH132-AC1 Name the data before the sign-in
  Given the options page with no sign-in
  When the page opens
  Then the text above "Sign in" names each kind of data that goes to the server
  And it says that Atode does not read page content or the browsing history
  And it says which actions agree to it
  And it links to the privacy policy
```

Proof: `apps/chrome_extension/test/options_view_test.dart`.

```gherkin
Scenario: GH132-AC2 Refuse plain http for a new sign-in
  Given an http server address that is not on this computer
  When the person selects "Sign in", or saves a token
  Then the options page shows an error and opens no window
  And the worker refuses the same message and stores nothing
  And an https address with a port or a path still works
  And https and http on localhost, 127.0.0.1, and [::1] still work
```

Proof: `server_url_test.dart`, `options_controller_test.dart`,
`sign_in_commands_test.dart`, and `settings_commands_test.dart`.

```gherkin
Scenario: GH132-AC3 Keep a stored http sign-in
  Given a stored sign-in for an http server on another computer
  When the options page opens and the person saves with no new token
  Then the sign-in stays and the extension checks the server
  And a new sign-in or a new token for that server is refused
  And the refusal does not change the stored sign-in
```

Proof: `options_controller_test.dart`, `settings_commands_test.dart`, and
`sign_in_commands_test.dart`.

```gherkin
Scenario: GH132-AC4 Tell the policy and the Store answers what the code does
  Given the privacy policy and the Store drafts
  When the tests compare them
  Then the policy says that the popup asks for the active tab when it opens
  And both name the version of the extension and a sign-in that is not finished
  And the data-use answers are the boxes that the live listing shows
```

Proof: `scripts/test_extension_store.py` and
`packages/atode_server/test/privacy_page_test.dart`.

```gherkin
Scenario: GH132-AC5 Update a browser that is signed in
  Given a browser that is signed in, and an update with this change
  When the person opens the options page
  Then the page shows the disclosure above "Sign in again"
  And the sign-in stays, and the page asks for no new consent
```

Proof: `options_view_test.dart` and `options_controller_test.dart`.
