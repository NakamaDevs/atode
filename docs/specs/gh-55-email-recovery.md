# GH-55 spec: account recovery by a one-use email link

Issue: [#55](https://github.com/NakamaDevs/atode/issues/55). Status: built. The deployed validation (GH55-AC22) waits for the owner steps.

## Goal

A person who lost every passkey gets back into the account with a link that
Atode sends to the email address of the account. The link works one time.
It ends with a new passkey and the list of devices.

## Owner decisions

- 2026-12-10, #55: recovery "by a one-use email link, not recovery codes
  alone". The order is spec, build, test, validate, release.
- 2026-12-11: the sender is Cloudflare Email Service
  ([findings](https://github.com/NakamaDevs/atode/issues/55#issuecomment-7599113070),
  [decision and cost](https://github.com/NakamaDevs/atode/issues/55#issuecomment-7645366717)).
  exe.dev email can only send to a person who wrote to the VM first.
- The owner makes the Cloudflare changes, the API token, and the DNS
  records. No agent reads the token.

## Scope and non-goals

In scope: a verified email address for each account, the recovery request,
the recovery link, the limits, the sender, the web pages, the privacy note,
and the deployment steps.

Not in scope:

- Sign-in by email link. The link only adds a passkey.
- Email for any other purpose. Atode sends two kinds of message: the
  address check and the recovery link.
- The saved recovery code and the recovery invite of the admin site
  (GH-53). They stay as they are.
- Email from Apple or Google sign-in (GH-53 Part G).

## What the person sees

1. On the account page, "Recovery email" shows the address, or a field to
   set one. After "Save", Atode sends a message with a link. The address
   counts only after the person opens that link.
2. On the sign-in page, "Lost your passkey?" opens `/recover`. The page has
   the saved recovery code (GH-53) and a field for the email address.
3. After "Send link", the page always says: "If an account has this
   address, we sent a link to it. The link works for 20 minutes."
4. The link opens `/recover-email`. The page has one button, "Make a new
   passkey". After the passkey prompt, the person is signed in and sees the
   account page with the passkeys and the devices, and this notice: "You
   are signed in with a new passkey. Check the lists below, and remove each
   passkey and device that you lost."

## Design

### The recovery link is a recovery invite

GH-53 left a hook: `Passkeys.createInvite(accountId: ...)` makes an invite
that adds one passkey to one account. The recovery link carries such an
invite, with a life of 20 minutes and the note `email recovery`. So the
link has the rules of an invite: 256 random bits, only the SHA-256 is
stored, bound to one account, and used in the same transaction that stores
the passkey. The registration gives the same web session as every web
sign-in. It is not a special session.

A new recovery request cancels the unused `email recovery` invites of the
account, so only the newest link works.

The code is in the URL fragment, as for every invite. It is in no request
line. The page takes it out of the address bar at once.

### Data

- `account.email`: the verified address, lower case, unique, or null.
- `account.emailVerifiedAt`.
- `email_verification`: one row for each account that waits for an address
  check: account (unique, cascade), the address, the SHA-256 of the code
  (unique), created at, expires at.
- `email_send`: one row for each message that Atode sent: account, kind
  (`verify` or `recover`), created at. It holds no address. The limits
  count these rows. The cleanup deletes rows older than one day, and
  address checks that ended.

### Routes

All are `POST` with a JSON body, on the public API port. Every answer has
`Cache-Control: no-store`. A browser must send the server's own `Origin`.

| Route | Needs | Does |
|---|---|---|
| `/auth/email/status` | web session | The address of the account, the address that waits, and if email is on |
| `/auth/email/set` | web session | Stores the address that waits and sends the check link |
| `/auth/email/remove` | web session | Deletes the address and the address that waits |
| `/auth/email/verify` | web session and the code | Makes the address that waits the address of the account |
| `/auth/email/recover` | nothing | Sends a recovery link when a verified account has the address |

### The sender

`POST {api}/accounts/{account_id}/email/sending/send` with a bearer token
([API reference](https://developers.cloudflare.com/api/resources/email_sending/methods/send/)).
The body has `from` (`{"address": ..., "name": "Atode"}`), `to`, `subject`,
`text`, and `html`. The server uses `dart:io`. No new dependency.

| Name | Meaning |
|---|---|
| `ATODE_EMAIL_FROM` | The sender address, on the domain that the owner onboarded |
| `ATODE_CLOUDFLARE_ACCOUNT_ID` | The Cloudflare account ID. Not a secret |
| password `cloudflareEmailToken` | The API token with `Email Sending Write` |
| `ATODE_EMAIL_API_URL` | Another API base. Only the test and development run modes take it |
| `ATODE_EMAIL_DAILY_MAX` | The most messages in 24 hours. Default 200 |

The three first values live in `shared/email.env` on the VM (mode 600).
With none of them, email is off. With only some of them, the server does
not start.

### Limits

| Limit | Value | Result |
|---|---|---|
| Messages for one account | 3 in one hour | No message. The answer does not change |
| Recovery requests from one IP | 5 in one hour | 429, for every address |
| Messages of the server | `ATODE_EMAIL_DAILY_MAX` in 24 hours | No message, one warning line |
| Recovery link | 20 minutes, one use | `invite_invalid` |
| Address check link | 60 minutes, one use | `email_invalid` |
| M9 limits | as they are | as they are |

## Acceptance criteria

**GH55-AC1. Set an address.** Given a web session and email on, when the
page posts a valid address to `/auth/email/set`, then the answer is 200,
`email_verification` has one row for the account with the hash of a new
code, and the sender gets one message to that address with a link
`<origin>/verify-email#<code>`. The address of the account does not change.

**GH55-AC2. A bad address.** Given a web session, when the address has no
`@`, has a blank or a control character, has no dot in its domain, or is
longer than 254 characters, then the answer is 400 `bad_email`, and nothing
is stored or sent.

**GH55-AC3. Verify.** Given a row of GH55-AC1, when a page with the web
session of the same account posts its code to `/auth/email/verify` before
60 minutes pass, then the account has the address in lower case and
`emailVerifiedAt`, and the row is gone. A second post of the code, an
unknown code, a late code, and a code of another account get 403
`email_invalid` and change nothing. Each such failure counts in the M9
failure limit. With no session the answer is 401, and the code still
works. So a person who only opens a link in a message cannot give the
address to the account of another person.

**GH55-AC4. One address, one account.** Given an account with a verified
address, when a second account verifies the same address, then the answer
is 403 `email_invalid` and the second account gets no address. Two
accounts that verify one address at the same time get one 200 and one 403.

**GH55-AC5. Remove.** Given a web session, when the page posts to
`/auth/email/remove`, then the account has no address and no address that
waits. A recovery request for the old address then sends nothing, and an
unused recovery link of the account gets 403 `invite_invalid`. A new
verified address ends the unused links too.

**GH55-AC6. Status.** Given a web session, then `/auth/email/status`
answers `{"available": bool, "email": string or null, "pending": string or
null}`. With no session, each of `status`, `set`, `remove`, and `verify`
answers 401.

**GH55-AC7. Ask for a link.** Given an account with a verified address and
at least one free slot in each limit, when anyone posts the address to
`/auth/email/recover`, in any letter case, then the sender gets one message
to that address with a link `<origin>/recover-email#<code>`, and an invite
exists for the account with the hash of the code and a life of 20 minutes.

**GH55-AC8. The same answer.** The answer of `/auth/email/recover` is 200
`{"ok":true}` for an address of an account, for an address of no account,
for an address that only waits for its check, for a text that is not an
address, and for an account that is at its limit. The server sends the
message after it answered, so the time of the answer does not show if the
address has an account.

**GH55-AC9. The link works one time.** Given the link of GH55-AC7, when the
person registers a passkey with its code, then the account has one more
passkey, the browser gets the web session cookie, and the invite is used.
A second registration with the code gets 403 `invite_invalid`. A code older
than 20 minutes gets 403 `invite_invalid`.

**GH55-AC10. The newest link.** Given two recovery requests for one
account, then the code of the first link gets 403 `invite_invalid`. Requests
at the same time leave one link that works.

**GH55-AC11. The limit of an account.** Given 3 messages for one account in
the last hour, when a fourth is due, then the sender gets nothing and no
invite or address check is made. For `set` the answer is 429
`too_many_emails`. For `recover` the answer is as in GH55-AC8.

**GH55-AC12. The limit of an IP.** Given 5 recovery requests from one IP in
the last hour, then the sixth gets 429 with `Retry-After`, for every
address.

**GH55-AC13. The limit of the server.** Given `ATODE_EMAIL_DAILY_MAX`
messages in the last 24 hours, when one more is due, then the sender gets
nothing and the log gets one warning line with no address. Address checks
can use half of the limit at most. So `set` at this limit answers 429
`too_many_emails`, and that answer does not depend on recovery requests.

**GH55-AC14. Email off.** Given none of the three sender values, then
`status` answers `available: false`, and `set`, `verify`, and `recover`
answer 503 `email_off`. Given only some of the values, or
`ATODE_EMAIL_API_URL` in the production run mode, the server does not
start, and the error names the variable and no value.

**GH55-AC15. The call to Cloudflare.** Given a message, then the sender
posts JSON to `/accounts/<id>/email/sending/send` with
`Authorization: Bearer <token>`, and a body with `from.address`,
`from.name` "Atode", `to`, `subject`, `text`, and `html`. An answer that is
not 200 with `success: true`, and a call longer than 10 seconds, give one
warning line with the status and the Cloudflare error codes only.

**GH55-AC16. Nothing in a log.** No log line, warning, error text, or trace
span of the server holds an email address, a code, or a link. A test reads
every line that the server wrote during the flows above.

**GH55-AC17. The web app: the account page.** Given a signed-in person and
email on, then the account page shows "Recovery email" with the address, or
"No address", and the address that waits with "Open the link in the
message". "Save" calls `set`, and "Remove" calls `remove`. With email off,
the section says that this server sends no email.

**GH55-AC18. The web app: ask for a link.** Given `/recover`, when the
person enters an address and selects "Send link", then the page shows the
text of step 3 above for every address. A 429 shows "Too many tries. Wait
an hour, then try again."

**GH55-AC19. The web app: the two link pages.** Given `/verify-email#<code>`
then the page takes the code out of the address, posts it, and shows "Your
recovery email is set." or "This link does not work. Set the address again
on the account page." With no session it shows "Sign in, then open the link
in the message again." Given `/recover-email#<code>`, then the page takes
the code out of the address and shows "Make a new passkey". After the
passkey, the page is `/` with the notice of step 4 and the two lists. A
used or late code shows "This link does not work. Ask for a new one."

**GH55-AC20. Cleanup.** The daily cleanup deletes `email_send` rows older
than one day and `email_verification` rows past their end.

**GH55-AC21. End to end, local.** Given the server with a stub of the
Cloudflare API, Chrome with a virtual authenticator, and a synthetic
account, then one run does: set the address, read the check link from the
stub, verify, sign out, ask for a link, open it, make a passkey, see the
device list, open the link again and see that it does not work.

**GH55-AC22. Deployed.** Given the deployed server with the owner's
Cloudflare values, when a synthetic account asks for recovery to a test
inbox, then a real message arrives, its headers show SPF, DKIM, and DMARC
pass, the link works one time, and a second use fails. `mise run smoke`
checks that `/auth/email/recover` answers 200 `{"ok":true}` for an address
at `example.invalid`, and that `/auth/email/status` answers 401.

**GH55-AC23. Documents.** `docs/privacy.md` names the email address as
personal data: why Atode keeps it, where it is, who gets it (Cloudflare),
and how a person deletes it. `docs/deployment.md` has the owner steps for
Cloudflare and `shared/email.env`.

## Privacy and security notes

- The address is new personal data. Atode keeps it only to send the two
  kinds of message. A person can remove it. Deleting the account deletes
  it.
- Cloudflare gets the address, and the text of each message. "Email
  preview" keeps sent messages for about seven days in the Cloudflare
  dashboard. The owner turns it off for the sending domain.
- A person who reads the mailbox of an account can take the account. This
  is the meaning of recovery by email. The list of devices after recovery
  lets the person remove what is lost.
- A recovery link is a secret for 20 minutes. It is in the fragment, so no
  server log has it.
- The message has no tracking and no remote content.

## What the local review changed

- The address check needs the web session of the account that asked for
  it. Before, the code alone was enough. Then an attacker could set the
  address of another person on the attacker's account, and that person
  could confirm it by opening the link.
- The recovery invite is made in the transaction that takes the slot and
  ends the older links, under the lock of the account.
- Two accounts that verify one address at the same time wait on an
  advisory lock. Before, the second got a database error whose text holds
  the address.
- Remove, and a new verified address, end the unused recovery links.
- Address checks can use half of the daily limit at most.

## Validation plan

1. Unit and integration tests for each criterion, written first.
2. `mise run e2e` with the stub (GH55-AC21).
3. `mise run deploy && mise run smoke && mise run e2e:deployed`.
4. The real flow of GH55-AC22, with the headers of the message in the
   release evidence. The address and the link are redacted there.

## Dependencies and order

The owner steps on Cloudflare must be done before step 4. Steps 1 to 3 do
not need them: with no `shared/email.env`, email is off.
