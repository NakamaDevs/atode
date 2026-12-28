# GH-84 spec: publish the Chrome extension in the Chrome Web Store

Issue: [#84](https://github.com/NakamaDevs/atode/issues/84). Component:
`chrome-extension`. Related: M3 ([m3-chrome-extension.md](m3-chrome-extension.md)),
#53 (the fixed extension ID and the `chromiumapp.org` redirect), #56 (the
secret-scan rule for the manifest key), #77 (the extension keeps no link
library), and the
[release workflow](release-workflow.md).

## Goal

People install Atode from the Chrome Web Store (the Store) under the
NakamaDevs publisher. The Store item is built from the same source and the
same release as the GitHub ZIP. Its disclosures agree with what the code
does. People who use the unpacked build today keep their links.

## Owner decisions and limits

- **Publisher.** The NakamaDevs publisher, developer email
  `nakamadevs.25@gmail.com`. The owner chose it. Its registration, its
  publisher name, and any existing item are **not verified**.
- **Agents do not** register, pay the fee, accept the developer agreement,
  add publisher members, upload, submit, publish, or change visibility.
  Each of these is an owner step in [the runbook](#owner-runbook).
- **No sign-in data in agent work.** No Google account sign-in, cookie,
  token, or recovery code goes into a prompt, a log, an evidence file, or
  the ZIP. An agent never drives a browser that is signed in to the
  publisher account.
- **No production allowlist change** (`ATODE_EXTENSION_IDS`,
  `ATODE_PASSKEY_ORIGINS`) before the Store ID is verified and the owner
  authorizes the release. Each entry is one exact 32-letter ID. No
  wildcard, no pattern.
- **No paid API.** Local checks, local E2E, and the release workflow only.
- **Delivery.** Solo trunk flow: each slice is a semantic commit on `main`
  with `Refs #84` (the last one `Fixes #84`), pushed inside the verify
  lock. The coordinator serializes the pushes. The Store ZIP comes only
  from `mise run release:dispatch chrome-extension <version>`.

## What exists today

Read on `main` at `1a04b67b` on 2026-12-15.

- `apps/chrome_extension/web/manifest.json`: Manifest V3, version
  `0.12.0`, `minimum_chrome_version` `120`, and a `key` that fixes the
  unpacked ID `hcmmleoimidfhekojfiemiehkocohfod`. Nobody keeps the private
  key of that `key` (docs/client-sign-in.md).
- Permissions: `storage`, `alarms`, `contextMenus`, `activeTab`,
  `identity`. Since #77 (`792797e8`) the manifest does not ask for
  `unlimitedStorage`. No `host_permissions`, no optional permissions,
  no content scripts.
- `scripts/extension_build.py check` already fails on: a manifest version
  that is not 3, a version that differs from the pubspec, a permission set
  that is not exactly the list, any host or optional permission, an inline
  script, a page that loads a script not in the build, a `.map` or `.deps`
  file, and the `sentry local` reporter in a release build.
- `extension_build.py zip` writes
  `build/atode-chrome-extension-<version>.zip` with the files at the root,
  fixed times, and sorted names. The release workflow attaches it. No
  `SHA256SUMS` is written for this component.
- Network: the extension calls only the server URL that the person sets.
  The default is `https://atode.nakamadevs.com/`. Sign-in uses
  `chrome.identity.launchWebAuthFlow` with
  `https://<extension id>.chromiumapp.org/oauth`. The server accepts that
  redirect only for an ID in `ATODE_EXTENSION_IDS`.
- Data read from the browser: the URL and the title of the current tab when
  the person clicks the toolbar button or the "Save to Atode" menu item, or
  the URL of a link the person right-clicks. No page content, no history,
  no other tab.
- Since #77 (`792797e8`, version 0.13.0) the extension keeps no link
  library. A save goes to the server at once. An outbox in
  `chrome.storage.local` holds the saves that wait: with no sign-in, or
  when the server does not answer. The popup lists and searches through
  the server. The first start of 0.13.0 moves the unsent links of an
  older version to the outbox, and then removes the old library
  (`old_library.dart`, GH77-AC42 and AC43). No export or import exists.
- `docs/privacy.md` lists server data. It has no section on the extension
  and no Limited Use statement. No public privacy page exists:
  `https://atode.nakamadevs.com/privacy` returns `400`, and
  `https://nakamadevs.com/privacy` returns `404` (checked on 2026-12-15).
- Field evidence: the GitHub `chrome-extension-v0.11.0` ZIP is installed
  unpacked and pinned on the MacBook Neo. A local save worked, and the
  sign-in of the extension opened the production sign-in page. Sync from
  that Mac is not verified. The source has no "Connect to Atode" label:
  the popup has "Set up sync", and the options page has "Sign in".

## Facts from the Store documentation

Read on 2026-12-15. Sources: [register](https://developer.chrome.com/docs/webstore/register),
[publish](https://developer.chrome.com/docs/webstore/publish),
[share ownership](https://developer.chrome.com/docs/webstore/share-ownership),
[distribution](https://developer.chrome.com/docs/webstore/cws-dashboard-distribution),
[privacy fields](https://developer.chrome.com/docs/webstore/cws-dashboard-privacy),
[Limited Use](https://developer.chrome.com/docs/webstore/program-policies/limited-use),
[MV3 requirements](https://developer.chrome.com/docs/webstore/program-policies/mv3-requirements),
[manifest key](https://developer.chrome.com/docs/extensions/reference/manifest/key),
[listing](https://developer.chrome.com/docs/webstore/cws-dashboard-listing).

- Registration needs a one-time fee and acceptance of the developer
  agreement. The account email cannot change later.
- An account can create one more publisher in its lifetime. Deleting a
  publisher does not give that quota back. Members have the roles Viewer,
  Item Manager, Editor, and Admin.
- A new publisher can publish at most two extensions.
- Public, Unlisted, and Private visibility get the **same review**.
  Private installs only for the account's trusted testers and the Google
  Groups that the publisher names.
- Submit has a "deferred publishing" choice: after review, the owner
  publishes by hand within 30 days, or the item goes back to draft.
- The Privacy tab needs: a single purpose, a reason for each permission, a
  remote-code answer, data-use boxes and certifications, and a privacy
  policy URL. The disclosures must agree with that policy.
- Limited Use needs this statement on a website of the extension: "The use
  of information received from Google APIs will adhere to the Chrome Web
  Store User Data Policy, including the Limited Use requirements."
- MV3: all logic is in the package. Syncing account data with a server is
  allowed.
- The Store gives the item its own ID and public key. The key page says to
  copy that public key into `key` to make an unpacked build get the Store
  ID.
- Listing assets: a 128x128 PNG icon (96x96 art with 16 px transparent
  padding), 1 to 5 screenshots of 1280x800 or 640x400, optional promo tiles
  440x280 and 1400x560.

## Decisions

1. **Two IDs, one canonical.** The Store ID becomes the canonical ID for
   people who install from the Store. `hcmmleoimidfhekojfiemiehkocohfod`
   stays the ID of the unpacked GitHub build and of the local tests. We do
   not have the private key of `hcmm…`, so the Store cannot keep that ID.
   We do **not** copy the Store key into the unpacked manifest: that would
   change the unpacked ID and hide the links of each unpacked install.
2. **The Store ZIP has no `key`.** The Store ZIP is the release ZIP with
   the `key` field removed and nothing else changed. A separate file,
   `atode-chrome-extension-<version>-store.zip`, holds it. The GitHub ZIP keeps
   its `key`. Both come from one build in one release run.
   `scripts/extension_store.py` has `zip`, `verify <zip>`, and
   `sums <file>`. `mise run extension:store-zip` writes
   `build/store/atode-chrome-extension-<version>-store.zip` and
   `build/store/SHA256SUMS`. `mise run extension:store-verify` runs the
   checks of AC3 on a ZIP.
3. **Checksums.** The release writes `SHA256SUMS` for both ZIPs. The owner
   uploads only a file whose sum matches the release.
4. **Allowlists add, never replace.** After the Store ID is verified,
   production gets `ATODE_EXTENSION_IDS=hcmm…,<store id>`. The passkey
   origin list gets the Store origin only if extension passkey sign-in
   needs it, and only through the passkey lane owner.
5. **Moving to the Store build.** The person keeps both installs side
   by side. The server holds the links, so the move is: update the
   unpacked install to 0.13.0 or later, sign in on it, and wait until its
   outbox is empty. Then sign in on the Store install, which reads the
   same links from the server. No export or import is needed: since #77,
   the only links that exist only in one install are in its outbox, and
   a sign-in sends them. After sign-in, the install also keeps
   `atode.recent.v1` (`RecentCache`, GH77-AC40): a copy of the last first
   page of the popup, at most 50 links, for a popup with no network. That
   copy comes from the server, and a sign-out removes it. No install deletes or empties the data of another
   install. The person removes the unpacked build only after the check
   of AC14.
6. **Privacy policy.** The policy lives in `apps/chrome_extension/store/privacy-policy.md`
   and the server serves it at `https://atode.nakamadevs.com/privacy`
   without sign-in. It holds the Limited Use statement. The listing names
   that URL.
7. **First visibility: Private** to trusted testers, with deferred
   publishing. Public comes only after the Store-ID tests pass and the
   owner approves.

## Out of scope

- Payment, in-app purchase, analytics, or any third-party data recipient.
- A new permission, a content script, or host permissions.
- Firefox, Edge, or Safari stores.
- Changes to passkey, extension storage (#76, #77, #81), or the reader.
- An export or import of links in the extension (see decision 5).

## Acceptance criteria

Each criterion names its proof. Gate labels: **now** (an agent can prove
it today), **owner** (needs an owner step), **draft-ID** (needs the Store
ID from an uploaded draft), **release** (needs owner release
authorization).

### Part 1: the Store package

```gherkin
Scenario: GH84-AC1 Build the Store ZIP from the release build
  Given a clean build of apps/chrome_extension
  When mise run extension:store-zip runs
  Then build/store/atode-chrome-extension-<version>-store.zip exists
  And manifest.json is at the root of the ZIP
  And its manifest is the build manifest without the key field
  And every other file has the same bytes as in the GitHub ZIP
  And two runs give the same bytes
```

Proof: `scripts/test_extension_store.py` (`scripts/extension_store.py`).
Gate: now.

```gherkin
Scenario: GH84-AC2 Write checksums for both ZIPs
  Given a chrome-extension release run
  When the publish job runs
  Then SHA256SUMS lists the GitHub ZIP and the Store ZIP
  And `shasum -a 256 -c SHA256SUMS` passes on the downloaded assets
```

Proof: `scripts/test_release.py` for the asset list; the release run for
the sums. Gate: now (test), release (run). First release run:
`chrome-extension-v0.13.0` has both ZIPs and `SHA256SUMS`. On 2026-12-15,
`shasum -a 256 -c SHA256SUMS` passed for both files. The Store ZIP
`2e27744ca6d62ff80e301b6b7ed32dd01b11c8469c98238aca02ba94869a4358` has no
`key`, and `extension_store.py verify` passed on it.

```gherkin
Scenario: GH84-AC3 Refuse a package that drifts
  Given a build with one problem from the drift list
  When mise run extension:store-verify runs
  Then it fails and names the problem
  And it writes no ZIP
```

The drift list:

- the manifest version differs from `pubspec.yaml`;
- `manifest_version` is not 3;
- the Store manifest still has a `key`;
- a permission is added or removed without a reason in the file of AC4;
- `host_permissions`, optional permissions, or `content_scripts` exist;
- a file outside the allowlist of names and extensions is present;
- a `.map`, `.deps`, `.env`, `.pem`, `.p8`, `.key`, dotfile, or test file
  is present;
- a file matches a gitleaks rule, except the allowed manifest key;
- a script names an `http` or `https` URL as a script source;
- compiled code holds `eval(` or `new Function(` with a remote string.

Proof: one unit test for each item of the list, with a temporary build
folder. Gate: now.

```gherkin
Scenario: GH84-AC4 Keep a reason for every permission and call
  Given apps/chrome_extension/store/permissions.json
  When the store check reads it with the manifest
  Then it has one reason for each manifest permission, with the user action
  And it has one entry for each network host, with the data sent and the trigger
  And each entry says how it serves the single purpose
  And the store check fails when the manifest and the file differ
```

Proof: the file, plus a unit test that compares it with the manifest. Gate: now.

The single purpose: "Save the page you are on to your Atode reading list,
and optionally sync that list with your Atode account."

### Part 2: the listing and the disclosures

```gherkin
Scenario: GH84-AC5 Draft the listing copy
  Given apps/chrome_extension/store/listing.md
  When a reviewer reads it against the source
  Then it has the name, the short description from the manifest, a detailed description, the category, and the language
  And the first sentence says what the extension does
  And it names the explicit save, the optional account sync, and the self-hosted server choice
  And it has the website https://atode.nakamadevs.com/ and a support link to the GitHub issues
  And it has no claim that the code does not support
  And it describes the offline saves that wait as their own item, not as an offline library
  And each claim is true for the exact final Store ZIP and its source
```

Since #77 and the owner decision in #81 (comment 7729595840), the server
holds the list and the search. The browser keeps the saves that wait and,
after sign-in, a copy of the last first page of the popup (at most 50
links, `atode.recent.v1`), which a sign-out removes. The copy names each
of these as its own item, never as an offline library. On 2026-12-15, `listing.md:34` of `origin/main` still said "Atode
works with no account. Your links stay in this browser." That sentence is
false for 0.13.0. The same check applies to the manifest description,
`privacy-practices.md`, and `test-instructions.md`. The check reads the
exact Store ZIP that the owner will upload, not only the source tree.

Proof: review against the source; a test that the short description equals
the manifest description. Gate: now.

```gherkin
Scenario: GH84-AC6 Make the store images from synthetic data
  Given the screenshot harness of GH-46 with synthetic links only
  When the store capture runs
  Then it writes 1 to 5 PNG screenshots of 1280x800
  And a 128x128 store icon with 96x96 art and transparent padding
  And a 440x280 small promo tile
  And a 1400x560 marquee promo tile
  And no screenshot or tile has an alpha channel or the name of a local build
  And no image shows a real account, email, token, or real saved link
```

Proof: `mise run extension:store-images` (`e2e/capture/store_images_test.dart`)
and `e2e/test/store_images_test.dart` check the sizes and the text; a person
looks at every image before commit. The command does not make the store icon.
Gate: now.

```gherkin
Scenario: GH84-AC7 Disclose the data use that the code has
  Given apps/chrome_extension/store/privacy-practices.md
  When a reviewer reads it against the source
  Then it lists the data that leaves the browser: the saved URL, title, and save time, the device name, and the sign-in tokens, sent only to the server that the person chose
  And it says that a save happens only on a click, and that sync happens only after sign-in
  And it maps each item to a Store data-use box and checks the three certifications
  And it answers "No, I am not using remote code" with the reason
  And each statement names the source file that proves it
```

Proof: review against the source and apps/chrome_extension/store/permissions.json. Gate: now.

```gherkin
Scenario: GH84-AC8 Publish a privacy policy that matches
  Given apps/chrome_extension/store/privacy-policy.md
  When the server is deployed
  Then https://atode.nakamadevs.com/privacy returns 200 without sign-in
  And the page holds the Limited Use statement word for word
  And it covers the extension data of GH84-AC7 and the server data of docs/privacy.md
  And a test fails when the policy and privacy-practices.md disagree on a data item
```

Proof: server route test; `curl` of the deployed page in the evidence.
Gate: now (text and route), release (deploy, through the server lane).

```gherkin
Scenario: GH84-AC9 Prepare the reviewer note
  Given apps/chrome_extension/store/test-instructions.md
  When a reviewer reads it against the source
  Then it tells a reviewer how to save a page with no account
  And it tells how to sign in with a reviewer test account that the owner makes
  And it holds no password, token, or code
  And it says the owner types the credentials into the Store form only
```

Accounts are invite-only, and sign-in uses a passkey or GitHub. The owner
picks one reviewer path before submission:

- **Option A:** a one-time invite link, valid for 7 days, that the owner
  types into the credentials fields of the Store form.
- **Option B:** the reviewer checks only the local save, with no account.

The owner's API token never goes to a reviewer.

Proof: review. Gate: now (text), owner (account).

### Part 3: test the exact artifact and the new ID

```gherkin
Scenario: GH84-AC10 Test the exact Store ZIP in a clean profile
  Given the Store ZIP from the release, with a matching SHA-256
  And a new Chrome profile with no Atode install
  When the ZIP is unpacked to a temporary folder and loaded unpacked for the test
  Then a click with no server puts the current page in the outbox
  And a second click on the same page shows the duplicate badge and keeps one waiting save
  And the waiting saves stay after the service worker stops
  And the evidence records that this load has a random ID, not the Store ID
```

Proof: `e2e/scenarios/gh84_store_zip_test.dart` with synthetic pages, local
only. Done in `4837dcdc` on 0.13.0. Gate: now.

```gherkin
Scenario: GH84-AC11 Keep the optional account flows of the Store build
  Given the Store ZIP loaded in a clean profile against the local dev stack
  And the dev stack allows the ID of that load
  When the person signs in, saves, syncs, and signs out
  Then the save reaches the server
  And sign out removes the tokens and keeps the waiting saves
  And a closed or refused sign-in window shows an error and keeps the waiting saves
```

Proof: local E2E against the dev stack, synthetic account. Gate: now.

```gherkin
Scenario: GH84-AC12 Send the waiting saves of one install before the move
  Given install A, the GitHub ZIP, with saves in its outbox and no sign-in
  And install B, the Store ZIP, in the same profile against the local dev stack
  When the person signs in on A and A sends its outbox
  And the person signs in on B with the same account
  Then B lists every save of A from the server
  And the outbox of A is empty and A still runs
  And B changed nothing in the storage of A
```

Proof: local E2E with two loaded ZIPs and a synthetic account. Gate: now.

```gherkin
Scenario: GH84-AC13 Register the Store ID exactly
  Given the owner uploaded a draft and copied its item ID
  When the agent adds that ID to the dev stack and to a staging test
  Then the server accepts https://<store id>.chromiumapp.org/oauth
  And it still refuses every other ID and every pattern
  And production keeps hcmmleoimidfhekojfiemiehkocohfod
  And the production change waits for the owner's release authorization
```

Proof: server test with the real Store ID; the deploy diff. Gate: draft-ID,
release.

```gherkin
Scenario: GH84-AC14 Move from the unpacked build side by side
  Given a profile with the unpacked GitHub build, updated to 0.13.0 or later
  When the person signs in on the unpacked build and its outbox is empty
  And the person installs the Store build in the same profile and signs in
  Then both installs run, each with its own ID
  And the Store build lists the same links as the unpacked build
  And the runbook tells the person to remove the unpacked build only after this check
```

Proof: a manual check by the owner on the MacBook Neo with the runbook,
after Private release. Gate: draft-ID, owner.

```gherkin
Scenario: GH84-AC18 Move a legacy 0.11.0 profile without loss
  Given a synthetic profile with the unpacked GitHub build 0.11.0 and its folder
  And one link that the server acknowledged, and one save that never synced
  When the person installs the Private Store build with the real Store ID and signs in
  Then the Store build shows the acknowledged link, checked by itself
  And the Store build shows the never-synced save, checked by itself
  And the old extension and its folder stay until both items are accounted for
  And no step deletes or silently migrates the old profile
```

The synthetic tests of AC10 to AC12 use a clean profile and one version.
They do not prove this move. The never-synced save reaches the server only
through the old install: by its own sync after sign-in, or after it
updates to 0.13.0 and sends its outbox (GH77-AC42). The record names the
path that was used. An item that the Store build does not show stops the
move. The person keeps the old extension and its folder, and reports it on
#84.

Proof: the owner's record on #84 with synthetic links only. Gate:
draft-ID, owner (Private release).

### Part 4: release and recovery

```gherkin
Scenario: GH84-AC15 Write the owner runbook
  Given docs/runbooks/chrome-web-store.md
  When a reviewer reads it against the source
  Then it has the owner steps of this spec in order, each with what to check and what to record
  And no step asks an agent to sign in, pay, accept terms, or add a member
  And it says what to do when the item is rejected, taken down, or bad after publish
```

Proof: review. Gate: now.

```gherkin
Scenario: GH84-AC16 Release to trusted testers first
  Given an approved review with deferred publishing and Private visibility
  When the owner publishes to the trusted testers
  Then a tester installs from the Store and passes GH84-AC10, GH84-AC11, GH84-AC14, and GH84-AC18 with the Store ID
  And Public or Unlisted waits for the owner's written approval on #84
```

Proof: the tester notes in `evidence/chrome-extension-v<version>/`. Gate:
owner, draft-ID.

```gherkin
Scenario: GH84-AC17 Recover from a bad Store version
  Given a published Store version with a defect
  When the owner follows the rollback section of the runbook
  Then the owner can roll back to the previous package in the dashboard, or ship a fixed version with a higher number
  And no step deletes user data
```

Proof: runbook review; a rollback is tried only if a real defect needs it.
Gate: owner.

## Owner runbook

The implementation writes this as `docs/runbooks/chrome-web-store.md`.
Order:

1. **Check the publisher.** Sign in to the developer dashboard as
   `nakamadevs.25@gmail.com` in your own browser. Record: registered yes or
   no, the publisher name, the item list, and the item limit. If an Atode
   item exists, reuse it. Do not make a second item.
2. **Register only if needed.** Accept the agreement and pay the fee
   yourself. Turn on two-step verification on the account first.
3. **Members.** Add members only if you want them. This issue does not
   need any.
4. **Trusted testers.** Add your tester Google accounts in the account
   settings.
5. **Upload a draft.** Download `atode-chrome-extension-<version>-store.zip` and
   `SHA256SUMS` from the GitHub release. Run
   `shasum -a 256 -c SHA256SUMS`. Upload that ZIP. Do not submit.
6. **Give the item ID.** Paste the 32-letter item ID in a comment on #84.
   The ID is public data, not a secret.
7. **Fill the tabs** from `apps/chrome_extension/store/`: listing, privacy practices,
   distribution (Private), and test instructions. Type the reviewer
   credentials only into the Store form.
8. **Authorize the allowlist.** Comment on #84 that production may add the
   Store ID. The agent then deploys with both IDs.
9. **Submit** with deferred publishing. After approval, publish to the
   trusted testers.
10. **Test** with the Store install (GH84-AC16) and the legacy move
    (GH84-AC18). Keep the old unpacked extension and its folder until
    both items of AC18 are accounted for. Then decide visibility.
    Record the decision on #84.
11. **Rollback.** For a bad version: roll back in the dashboard when it
    offers it, or upload a fixed version with a higher number. Never
    remove the item to fix a defect: that removes it for every user.

## Current gates and earliest evidence

| Gate | Blocks | Who clears it |
|---|---|---|
| Publisher registration and existing items | AC13, AC14, AC16, AC17 | Owner, runbook steps 1 and 2 |
| Draft upload gives the Store ID | AC13, AC14, AC16 | Owner, runbook steps 5 and 6 |
| Public privacy page deployed | Submission | Server deploy through the coordinator |
| Production allowlist change | Store sign-in | Owner authorization on #84 |
| Store copy true for the final ZIP (AC5) | Submission | Implementer slice; `listing.md:34` is false today |
| Legacy 0.11.0 move (AC18) | Public install | Owner, with the Private Store build |
| Submission and visibility | Public install | Owner |

Earliest evidence an agent can produce now, in this order:

1. AC1 and AC3: unit tests of the Store ZIP and the fail-closed checks.
2. AC4: `apps/chrome_extension/store/permissions.json` with its manifest test.
3. AC5 to AC7 and AC9: the drafts in `apps/chrome_extension/store/`.
4. AC10: the exact-ZIP E2E in a clean profile.
5. AC11 and AC12, then AC8.
6. AC6 after #87 is on `main` (the screenshot gallery fails).

## Implementation slices

Each slice is one semantic commit on `main` with `Refs #84`, local TDD
first, and a `CHANGELOG.md` line when the extension changes.

1. `feat(extension)`: `store-zip` and the fail-closed checks (AC1, AC3).
2. `docs(extension)`: permissions and calls table with its test (AC4).
3. `docs(extension)`: listing, privacy practices, reviewer note drafts (AC5,
   AC7, AC9).
4. `feat(extension)`: store images from synthetic data (AC6).
5. `ci(release)`: the Store ZIP and `SHA256SUMS` in the release (AC2).
6. `test(e2e)`: the exact-ZIP test (AC10, AC11).
7. `test(e2e)`: the move of waiting saves between two installs (AC12).
8. `feat(server)`: the `/privacy` page (AC8), after the server lane agrees.
9. `docs(runbook)`: the owner runbook (AC15).
