# Runbook: publish Atode in the Chrome Web Store

Spec: [GH-84](../specs/gh-84-chrome-web-store.md). Issue:
[#84](https://github.com/NakamaDevs/atode/issues/84).

This runbook is for the owner. Each step says what to do, what to check,
and what to record on #84. An agent does not do any step that signs in to
the Store, pays, accepts terms, adds a member, uploads, submits, or
publishes. An agent changes the production allowlist only after the
owner's written authorization on #84 (step 8).

Never put a password, a token, a recovery code, or an invite link in a
comment, a commit, a log, or a screenshot. The Store item ID is public
data. You can post it.

For a later version, the owner can use the "Store publish" workflow in place
of steps 5 and 9. See
[Publish to the Chrome Web Store](../releasing.md#publish-to-the-chrome-web-store)
(#127).

## Before you start

- The publisher is NakamaDevs, with the developer account
  `nakamadevs.25@gmail.com`. The owner chose it. Its registration was not
  verified when this runbook was written.
- The upload is the Store ZIP of a GitHub release:
  `atode-chrome-extension-<version>-store.zip`. It has no manifest `key`.
  Never upload `atode-chrome-extension-<version>.zip`: that is the
  unpacked build, and it has the key of the ID
  `hcmmleoimidfhekojfiemiehkocohfod`.
- The Store gives the item a new ID. The unpacked build keeps
  `hcmmleoimidfhekojfiemiehkocohfod`. The two are separate extensions.

## Steps

### 1. Check the publisher

Sign in to the [developer dashboard](https://chrome.google.com/webstore/devconsole)
as `nakamadevs.25@gmail.com`, in your own browser.

- Check: is the account registered? What is the publisher name? Which
  items does it have? How many items can it still publish? A new
  publisher can publish at most two extensions.
- If an Atode item exists, use it. Do not make a second item.
- Record on #84: registered yes or no, the publisher name, the item list
  (names only), and the item limit.

### 2. Register, only if step 1 says no

- Turn on two-step verification on the Google account first.
- Accept the developer agreement and pay the one-time fee yourself.
- The account email cannot change later. An account can make one more
  publisher in its lifetime, and deleting a publisher does not give that
  back.
- Record on #84: the date of the registration. Do not post a receipt.

### 3. Members

This work needs no member. Add a member only if you want one. The roles
are Viewer, Item Manager, Editor, and Admin.

- Record on #84: "no members added", or the role that you gave.

### 4. Trusted testers

Add the Google accounts of your testers in the account settings of the
dashboard, or name a Google Group.

- Record on #84: the number of tester accounts. Not their addresses.

### 5. Upload a draft

1. On the GitHub release `chrome-extension-v<version>`, download
   `atode-chrome-extension-<version>-store.zip` and `SHA256SUMS` into one
   empty folder.
2. In that folder, run:

   ```sh
   shasum -a 256 -c SHA256SUMS
   ```

   The line of the Store ZIP must say `OK`. If it does not, stop and
   comment on #84.
3. Optional, from a checkout of the release tag:

   ```sh
   mise run extension:store-verify -- <folder>/atode-chrome-extension-<version>-store.zip
   ```

   It must say `Store checks passed. Nothing was changed.`
4. In the dashboard, choose "Add new item" (or the existing Atode item),
   and upload that ZIP. **Do not submit.**

- Record on #84: the version, the SHA-256 of the uploaded ZIP, and that
  the item is a draft.

### 6. Give the item ID

Copy the 32-letter item ID from the dashboard.

- Record on #84: the item ID.
- The ID stays the same for each later version of the item. So you can get
  it early: upload the Store ZIP of an older release as the draft, and
  upload the newer ZIP to the same item later.
- After this, an agent can run GH84-AC13 on the dev stack and on a
  staging test with the real ID. Production does not change yet.

### 7. Fill the tabs

Use the files in `apps/chrome_extension/store/`:

| Dashboard tab | File |
|---|---|
| Store listing | `listing.md`, and the images in `images/` (GH84-AC6) |
| Privacy | `privacy-practices.md`, and the reasons in `permissions.json` |
| Distribution | Visibility **Private**, to your trusted testers |
| Test instructions | `test-instructions.md` |

- Choose the reviewer path of `test-instructions.md` (option A, a
  one-time invite link, or option B, no account). For option A, type the
  invite link only into the "Credentials" fields of the Store form.
- The privacy policy URL is `https://atode.nakamadevs.com/privacy`. Check
  that it opens without a sign-in before you submit (GH84-AC8).
- Record on #84: the reviewer path (A or B), and that the tabs are
  filled. Not the invite link.

### 8. Authorize the allowlist

Comment on #84 that production may add the Store ID.

- An agent then deploys `ATODE_EXTENSION_IDS` with both IDs:
  `hcmmleoimidfhekojfiemiehkocohfod,<store id>`. It adds the ID. It never
  removes `hcmm...` and never uses a pattern.
- Without this change, the Store build saves links that wait, but its
  sign-in fails: the server refuses the redirect
  `https://<store id>.chromiumapp.org/oauth`.
- The change is one line in `deploy/compose.yaml`, with no space after the
  comma:

  ```yaml
  ATODE_EXTENSION_IDS: hcmmleoimidfhekojfiemiehkocohfod,<store id>
  ```

  The test `test_GH53_AC31_the_server_knows_the_id_of_the_extension_manifest`
  in `scripts/test_deploy_files.py` expects exactly one ID, so it changes
  in the same commit. A server deploy then makes it active. A bad ID stops
  the server at its start.
- Record: your authorization comment. The agent adds the deploy run.

### 9. Submit

Submit the draft with **deferred publishing**.

- After the approval, you have 30 days to publish by hand. After that,
  the item goes back to draft.
- Publish to the trusted testers (Private).
- Record on #84: the submission date, the review result, and the
  publish date.

### 10. Test with the Store install, then decide visibility

The testers install from the Store, with the real Store ID.

1. **GH84-AC16.** A tester repeats the checks of GH84-AC10 and GH84-AC11
   with the Store install: a save before the sign-in waits, a second save
   of the same page shows `=`, the waiting save is still in the popup
   after you quit and open Chrome again, then sign-in, sync, a refused
   sign-in, and a sign-out. The automated tests restart only the service
   worker, so the Chrome restart is a new manual check.
2. **GH84-AC14 (move side by side).** On the MacBook Neo, in the profile
   with the unpacked build:
   1. Update the unpacked build to 0.13.0 or later.
   2. Sign in on the unpacked build. Open its popup. Wait until no save
      shows "Waits for the server".
   3. Install the Store build in the same profile, and sign in with the
      same account.
   4. Check that the Store build lists the same links as the unpacked
      build, and that both builds still run.
3. **GH84-AC18 (move of an old 0.11.0 profile).** Use a synthetic
   profile with the unpacked GitHub build 0.11.0 and its folder. Use
   synthetic links only. The profile has two items:
   - one link that the server acknowledged;
   - one save that never synced.

   Install the Private Store build, with the real Store ID, and sign in.
   Then check each item by itself:
   1. The Store build shows the acknowledged link.
   2. The Store build shows the never-synced save. That save reaches the
      server only through the old install: by its own sync after the
      sign-in, or after it updates to 0.13.0 and sends its outbox
      (GH77-AC42). Record the path that was used.

   If the Store build does not show an item, stop the move. Keep the old
   extension and its folder, and report it on #84.
4. **Keep the old build.** Do not remove the unpacked extension, and do
   not delete its folder, until both items of GH84-AC18 are accounted
   for, and GH84-AC14 passed. No step deletes the old profile or moves
   its data silently.
5. Decide the visibility: stay Private, or go Unlisted or Public. Public
   and Unlisted get the same review as Private.

- Record on #84: the tester notes (in
  `evidence/chrome-extension-v<version>/`), the result of each check,
  and your written visibility decision. Unlisted or Public waits for
  that comment.

### 11. Rollback and recovery

**A version is bad after publish:**

1. If the dashboard offers a rollback to the previous package, use it.
2. If it does not, fix the defect, release a new version with a higher
   number through the release workflow, and upload that Store ZIP (step
   5). A version number can never go down.
3. Never remove the item to fix a defect. That removes it for every user.
4. No step deletes user data. The links are on the server. A save that
   waits stays in the browser of the person until it reaches the server.

**The review rejects the item:**

1. Read the reason in the dashboard and in the email.
2. Comment on #84 with the reason, without account data.
3. An agent fixes the package or the copy. A new version goes through the
   release workflow, then steps 5 and 9 again.

**Google takes the item down:**

1. Do not upload a new item to get around the takedown.
2. Comment on #84 with the notice, without account data.
3. Decide with the agent whether to appeal or to fix. The unpacked
   GitHub build keeps working for the people who use it.

**The Store ID changes or the item is gone:** keep `hcmm...` in
`ATODE_EXTENSION_IDS`. Remove a Store ID from production only after you
authorize it on #84.
