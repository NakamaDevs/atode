# Enhanced Safe Browsing trust of the Atode Store item

Date: 2026-12-24. Updated: 2026-12-28. Issue: [#132](https://github.com/NakamaDevs/atode/issues/132).
Spec of the fixes: [gh-132-store-trust.md](../specs/gh-132-store-trust.md).
Publication work: [#84](https://github.com/NakamaDevs/atode/issues/84).

## Update of 2026-12-28

- Google approved 0.16.0. The Store installed it on 2026-12-28.
- **The owner still sees the warning on that day.** So the approval of a
  second version did not remove it.
- 0.16.0 does not have the fixes of this branch. The gaps with the status
  "Fixed" below are in 0.16.0 too.
- The fixes close policy gaps. Nothing shows that they remove the warning.
- The public listing shows 0.16.0, "Updated December 28, 2026". Its text
  still says "Click the Atode button" to save. The five data-use boxes did
  not change.
- ATODE-MAIN read the owner's dashboard on 2026-12-28. 0.16.0 is "Published -
  public". The item list and the draft status page show no warning. The
  account notifications page says that there are no notifications. **Not
  seen:** the "Published" tab of the status page.
- The dashboard shows the publisher name NakamaDevs. At 15:05 the public
  listing still showed the old name, which is an email address. The contact
  email is verified. The account is a non-trader. The listing shows a full
  postal address.
- `nakamadevs.com` is verified in Google Search Console, with a TXT record in
  Cloudflare. **The record must stay.**
- The Official URL is not selected yet. The owner selects it in the
  dashboard, as a draft for the submission of 0.17.0.

## Short answer

**The reason for the warning is not known.** Chrome gives none, and no public
page gives one for Atode. Two facts agree with the general guidance of Google
for a new developer:

- 0.15.0 is the first version that the Store published for this item. It was
  published on 2026-12-23. On that day the Store API said "published version:
  none" before the upload.
- Google says that a new developer needs "at least a few months" of
  compliance ([S1], [S2], [S3]).

This is a likely explanation, not a proof. Google gives no date and no
guarantee. A few months of compliance is a condition that we cannot make
shorter.

## Baseline (step 1)

This is the state on 2026-12-24. The package of 0.16.0 was not compared.

| Item | Value | Source |
|---|---|---|
| Store item ID | `demonegdocanclehldpdkjjfacaddibe` | Listing |
| Version | 0.15.0, updated on 2026-12-23 | Listing, read on 2026-12-24 |
| Shipped package | CRX3, SHA-256 `9433622f5e3e50994bf9a607291ca57ba44725598163b9efc14f83ad499d7d67` | Public update service of Google |
| Release package | `atode-chrome-extension-0.15.0-store.zip`, SHA-256 `035ab8c3c7713221f8ddc929a2a6357d82523f75cbc522c8398c48123612d6ba` | GitHub release |
| Warning | "not trusted by Enhanced Safe Browsing" | #132 |
| Chrome version, protection mode, exact place of the card | **Not recorded** | The owner |

The shipped CRX is the release ZIP. 16 of 17 files have the same bytes. The
Store added `update_url` to the manifest, and its signature file
`_metadata/verified_contents.json`. The unpacked builds have a different ID
(`hcmmleoimidfhekojfiemiehkocohfod`), so they are not this item.

## What Google says

- "Any extensions built by a developer who follows the Chrome Web Store
  Developer Program Policies, will be considered trusted". A new developer
  needs "at least a few months" ([S1], 2021). The help page says "generally
  takes a few months" ([S2]).
- The **Established Publisher badge** uses almost the same words. It has two
  conditions: a verified publisher identity, and a good record with Google
  services and the policies. It is automatic ([S3], updated on 2026-12-15).
- "Verified" there means an Official URL: a site that the publisher verified
  in Google Search Console ([S4]).
- **Not known:** whether the badge and the trust status use the same signal.
  The words are close, but no page says that they are the same.
- Other developers asked for exact criteria and got none in public ([S5]).

## Publisher and review history (step 2)

| Date | Fact | Source |
|---|---|---|
| 2026-12-22 | 0.14.0 rejected, "Purple Potassium": `storage`, `alarms`, and `tabs` requested but not used | #123 |
| 2026-12-22 | 0.14.1 made the use visible in the built code | #123 |
| 2026-12-23 | 0.15.0 submitted. The API said: published none, submitted 0.14.0 `REJECTED` | Run 51275981107 |
| 2026-12-23 | 0.15.0 published | Listing |
| 2026-12-28 | 0.16.0 approved and installed from the Store. The warning stays | The owner; listing |

The rejection was corrected, and Google then approved 0.15.0 and 0.16.0. **Not known:**
whether a rejected submission has an effect on the trust status, and whether
the dashboard or the publisher email has another notice. Only the owner can
read those.

What the public listing shows about the publisher:

- "Offered by" shows the publisher email, not a name.
- It has no Official URL and no Established Publisher badge. So the listing
  does not show a verified publisher.
- It shows a physical address. Google requires one only for an item that
  sells something ([S6]).

## Policy matrix (steps 3 to 6)

Status: **OK**, **Fixed** (in the branch, not released), **Owner** (needs a
dashboard step), **Unknown**.

| Requirement | Atode evidence | Status | Next action |
|---|---|---|---|
| Single purpose | One purpose in `permissions.json` and `privacy-practices.md`; a test compares them | OK | None |
| Narrowest permissions | Five permissions, no host permission, no content script. Each has a use in the shipped code. `activeTab` cannot give all tabs of a window, so "Save all tabs" needs `tabs` | OK | See "Choices" |
| No remote code, Manifest V3 | Shipped CRX: no `eval(`, `new Function`, `importScripts`, or remote script. `extension_store.py verify` checks each release | OK | None |
| Readable code | dart2js output, minified, not obfuscated. Google approved 0.15.0 and 0.16.0 | OK | None |
| Accurate listing | The live text says "Click the Atode button" to save. Since 0.15.0 a click opens the popup and saves nothing. The same text is live on 2026-12-28 | **Owner** | Paste the text of `listing.md` |
| Accurate screenshots | The one image shows the popup before 0.15.0. It has no "Save this page" and no "Search" button. Since 0.16.0 the popup also has a new look (#134). The image was not looked at again on 2026-12-28 | **Owner** | Replace the image |
| Privacy policy: public, current | `/privacy` answers 200 and has the text of `main`. It did not name the tab read of the popup (#101), the version of the extension in each read, and a sign-in that is not finished | **Fixed** | Server deploy |
| Privacy fields agree with the code | Live: personal, authentication, location, web history, website content. They agree with the definitions of the Store. The draft in the repository said "No" for two | **Fixed** (draft) | None on the dashboard |
| Disclosure and consent in the product | 0.15.0 and 0.16.0 name "links" only, with no link to the policy | **Fixed** | Extension release |
| Encryption in transit | 0.15.0 and 0.16.0 accept `http` on any host. The default server uses `https` | **Fixed** | Extension release |
| Encryption at rest | The FAQ asks for "a strong encryption method". The refresh token is in `chrome.storage.local`. No document says whether the disk of the server and the backups are encrypted | Unknown | Ask exe.dev; see "Choices" |
| Limited Use statement | In the live policy, word for word | OK | None |
| No human reads user data | The admin site shows no link. The policy does not say who can read the database | **Owner** | Approve a sentence; see "Choices" |
| Two-step verification | Required before a publication | Unknown | Owner confirms |
| Working product | Self-hosting: "Sign in" of the Store build does not work with `deploy/selfhost/`, which allows only the `hcmm…` ID. A token works, and `docs/self-hosting.md` says so. The listing does not | Gap | Separate issue |

Data flow, in one line for each kind: `privacy-practices.md` has the table
with the trigger, the destination, and the source file. The retention and the
deletion are in [privacy-policy.md](../privacy-policy.md).

Two pages of Google disagree about the disclosure. The FAQ says that a
disclosure in the listing "does not satisfy" the rule ([S7], question 10).
The troubleshooting page says that the listing "is sufficient" ([S8], Purple
Nickel). The fix follows the stricter page.

## Choices for the owner

1. **`tabs` as an optional permission.** "Save all tabs" could ask for `tabs`
   at the first use. `activeTab` is then enough for one page. The install
   would not show "Read your browsing history". It is a change of the
   product, and the Store needs a new review. The current use is permitted.
2. **Human access.** Proposed sentence for the policy, if it is true:
   "Nobody at NakamaDevs reads your links, unless you ask for help with a
   specific link, or it is necessary for security or the law."
3. **Session names in an address.** "Open session" opens
   `/?tag=session:<name>` on the server. An address can be in a log. The
   Store tells developers not to put user data in a query ([S8], Purple
   Copper). A fragment (`#`) would not reach the server. This needs a change
   of the web app too.
4. **The effective date of the privacy policy.** Server 0.17.1 sets it to
   December 28, 2026, the planned day of the deploy. If the deploy is on
   another day, change the date first.

## Path, in priority order

| # | Step | Who |
|---|---|---|
| 1 | Read the "Published" tab of the status page and the publisher email for a policy notice. A notice changes this plan. The item list, the draft status page, and the account notifications show none (2026-12-28) | Owner |
| 2 | Correct the live listing text and replace the screenshot | Owner |
| 3 | Select `nakamadevs.com` as the Official URL, for the submission of 0.17.0. The publisher name and the Search Console check are done (2026-12-28) | Owner |
| 4 | Decide on the address of the listing | Owner |
| 5 | Record the Chrome version, the protection mode, and the place of the warning | Owner |
| 6 | Push the branch, deploy the server (policy), and then release the extension | Owner authorizes |
| 7 | Send the question below to Google, if step 1 shows no reason | Owner |
| 8 | Look at the same item again each month, and after each published version | Owner or agent |

Avoid a rejected submission: run `mise run extension:store-verify` first, and
do not submit small versions often.

**How to look again.** Open the listing in a Chrome with Enhanced protection
on, in a profile that does not have Atode. Select "Add to Chrome" and read
the dialog. Then select "Cancel" or "Close". Do not change the protection
mode, and do not remove an install. Record the date, the Chrome version, the
item version, and the text.

| Date | Item version | Chrome | Result |
|---|---|---|---|
| 2026-12-24 | 0.15.0 | Not recorded | Not trusted |
| 2026-12-28 | 0.16.0 | Not recorded | Not trusted (the owner) |

## Tests of the branch

The changes are in the spec. After 2026-12-24 the branch moved to a newer
`main`, with the new popup and options page (#133, #134), and its texts
changed. **The full checks did not run again after that.** The release
evidence must have a new run.

Local checks on 2026-12-24, on the old base:

- The gates of `mise run verify`, run one by one: passed. The Dart gate ran
  only the packages that the change can affect.
- 13 E2E files of the extension passed, with Chrome for Testing 149 and
  temporary profiles. The exact Store ZIP (GH84-AC10 to AC12) is in them.
- GH53-AC34 failed first: the policy link was the first action of the page.
  The link changed, and the check passed. After that change, only GH53, GH84,
  and GH111 ran again.
- GH111-AC7 failed one time: its server did not start in 120 s while three
  groups ran together. It passed in the next run.
- Not run: the other E2E files, the desktop acceptance, the deployed E2E, and
  a Store install. `docs/screenshots/` still shows the old options page.

## Draft question for Google

**Not sent.** The route is the
[One Stop Support form](https://support.google.com/chrome_webstore/contact/one_stop_support),
from the publisher account.

> Item: demonegdocanclehldpdkjjfacaddibe (Atode), version 0.16.0.
>
> Chrome says that this item is not trusted by Enhanced Safe Browsing. The
> item was first published on December 23, 2026. Version 0.14.0 was rejected
> on December 22 (Purple Potassium). We corrected that. 0.15.0 and 0.16.0
> were approved, and the message still shows with 0.16.0.
>
> 1. Is the status caused by the age of the publisher, or by a specific
>    policy problem?
> 2. Does the rejected version have an effect on the status?
> 3. Does a verified Official URL have an effect on the status?
> 4. How and when is the status calculated again? Can we ask for a review?

## Sources

All read on 2026-12-24. Only the public listing was read again on
2026-12-28.

- [S1]: Google blog, 2021
- [S2]: Chrome Web Store Help, install and manage extensions
- [S3]: Discovery on the Chrome Web Store, item badges
- [S4]: Listing information, verified publisher status
- [S5]: a public request for criteria
- [S6]: Set up a developer account
- [S7]: User Data FAQ
- [S8]: Troubleshooting violations
- [Program Policies](https://developer.chrome.com/docs/webstore/program-policies/policies)

[S1]: https://blog.google/intl/en-in/company-news/technology/new-protections-enhanced-safe-browsing-users-chrome/
[S2]: https://support.google.com/chrome_webstore/answer/2664769
[S3]: https://developer.chrome.com/docs/webstore/discovery
[S4]: https://developer.chrome.com/docs/webstore/cws-dashboard-listing#display-your-verified-publisher-status
[S5]: https://github.com/GoogleChrome/developer.chrome.com/issues/1109
[S6]: https://developer.chrome.com/docs/webstore/set-up-account
[S7]: https://developer.chrome.com/docs/webstore/program-policies/user-data-faq
[S8]: https://developer.chrome.com/docs/webstore/troubleshooting
