# Chrome Web Store test instructions draft

Draft for GH-84 (GH84-AC9). The owner types this text into the "Test
instructions" field of the Store dashboard.

**This file holds no password, token, or code.** The owner makes the
reviewer test account and types its sign-in details into the Store form
only. Do not add them to this repository, to an issue, or to a log.

## Note for the reviewer: the `tabs` permission

Paste this before the steps.

> Atode asks for `tabs` mainly for one feature: "Save all tabs" saves the address
> and the title of each web tab of the current window as one session, and
> then closes the saved tabs. `activeTab` gives only one tab, so it is not
> sufficient. "Open Atode" and "Open session" also use `tabs`, to find a tab
> that shows the Atode server. Atode reads the tabs only after a click on
> the button, in the popup, or in the menu of the button, or after a
> shortcut. It does not read the browsing history or the content
> of a page, it has no content script, and it asks for no host permission.
> Steps 8 and 9 of "Sign in and sync" show the feature. It needs a
> sign-in.

## Text for the reviewer

Atode saves the page you are on to a reading list on an Atode server.
The list and the search come from the server after you sign in. Before
the sign-in, a save waits in the browser.

### Save a page before the sign-in

1. Open any web page, for example https://example.com/.
2. Click the Atode button in the toolbar. The popup opens and saves
   nothing. Click "Save this page". The popup shows the page in the list,
   as a save that waits. The button shows a badge.
3. Click "Save this page" again. Atode does not add a second copy.
4. Right-click a link on a page and choose "Save to Atode". The popup
   shows that link as a save that waits.
5. In the popup, choose the title of a link. The page opens in a new tab. A
   save that waits shows "Waits for the server" and has no buttons. "Mark read" and "Archive" show
   after the sign-in.

No data leaves the browser in these steps.

### Sign in and sync

An Atode account needs an invite. The "Credentials" fields of this form
hold a one-time invite link for a test account.

1. Open the invite link. Enter a name and select "Make a passkey". Your
   device saves the passkey. Save the recovery code that the page shows.
2. In the Atode popup, choose "Set up sync". The options page opens in a
   tab.
3. Keep the server URL `https://atode.nakamadevs.com/`. The text above "Sign
   in" names the data that goes to this server, and links to the privacy
   policy.
4. Choose "Sign in". A sign-in window opens on the Atode server. Sign in
   with the passkey of step 1.
5. The window closes. The options page shows "Signed in as" with the
   account name and the device name.
6. Open the popup. The saves of the first steps are now in the list from
   the server. Type a word of a title in the search field and press
   Enter.
7. Save a page. Open https://atode.nakamadevs.com/ and sign in with the
   passkey. The page is in the list.
8. Open three web pages in one window. In the popup, type a session name
   and choose "Save all tabs". The Atode web app opens with the session,
   and the saved tabs close. Open the popup again, choose "Sessions", then
   "Open 3 tabs" (or the number that the popup shows). A new window opens
   with the pages. The options page can keep the tabs open.
9. Open three web pages again. Press `Alt+Shift+1`. Atode saves all tabs
   in the same way. `Ctrl+Shift+P` (`Command+Shift+P` on macOS) saves only
   the tab that you see. Another extension can have these keys. Then use
   the right-click menu of the Atode button.
10. In the popup, choose "Sign out". The extension forgets its
    sign-in. A save after the sign-out waits in the browser again.

## Owner steps (not for the reviewer)

- Choose the reviewer path before the submission:
  - **Option A**: make a one-time invite link in the admin site on the day
    of the submission. Type it only into the Store "Credentials" fields.
    The link works one time, for 7 days (`docs/passkeys.md`). A review
    that starts later finds a dead link.
  - **Option B**: give no account. The note then says that sync needs an
    invite, and the reviewer tests only the saves that wait. The review can
    still ask for an account. Since 0.14.0 this is a weak choice: "Save all
    tabs", the reason for `tabs`, needs a sign-in, so the reviewer cannot
    see it.
- Never give the reviewer the owner's API token or the owner's account.
- After the review, revoke the test account devices in the admin site.
- The sign-in of the Store build works only after the server has the Store
  item ID in `ATODE_EXTENSION_IDS` (step 8 of
  `docs/runbooks/chrome-web-store.md`).

## Open items

- The owner chooses option A or option B.
- GH84-AC11 proves that a sign-out removes the device tokens and keeps
  the saves that wait (`e2e/scenarios/gh84_store_zip_test.dart`).
