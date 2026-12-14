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

```gherkin
Scenario: GH55-AC1 Request address verification
  Given I have a web session and email is on
  When the page posts a valid address to /auth/email/set
  Then the response is 200 and email_verification has one row for my account with a new code's hash
  And the sender gets one message to that address with <origin>/verify-email#<code>
  And the account's current address stays unchanged
```

```gherkin
Scenario: GH55-AC2 Reject a malformed address
  Given I have a web session
  When I submit an address with any of these defects
    | Defect                       |
    | Missing @                    |
    | A blank or control character |
    | No dot in the domain         |
    | More than 254 characters     |
  Then the response is 400 bad_email and the server stores and sends nothing
```

```gherkin
Scenario: GH55-AC3 Verify an address on the same account
  Given GH55-AC1 created a row and the browser has a session for the same account
  When the page posts its code to /auth/email/verify before 60 minutes pass
  Then the account gets the lowercase address and emailVerifiedAt
  And the server deletes the row

Scenario: GH55-AC3 Refuse invalid verification codes
  Given a signed-in account submits a used, unknown, late or other account's code
  When the server validates it
  Then it returns 403 email_invalid without changes
  And each failure counts toward the M9 failure limit

Scenario: GH55-AC3 Require a session to verify an address
  Given a browser has no session
  When it submits an otherwise valid code
  Then the server returns 401 and the code still works
```

```gherkin
Scenario: GH55-AC4 Reserve a verified address for one account
  Given one account has a verified address
  When another account tries to verify the same address
  Then the server returns 403 email_invalid and the second account receives no address

Scenario: GH55-AC4 Resolve concurrent verification
  Given two accounts have verification codes for one address
  When they verify the address at the same time
  Then one gets 200 and the other gets 403
```

```gherkin
Scenario: GH55-AC5 Remove a recovery address
  Given I have a web session
  When the page posts to /auth/email/remove
  Then the account has neither a verified nor a pending address
  And recovery requests for the old address send nothing
  And an unused recovery link gets 403 invite_invalid
  And verifying a new address also ends unused links
```

```gherkin
Scenario: GH55-AC6 Report email status
  Given I have a web session
  When the page calls /auth/email/status
  Then the response is {"available": bool, "email": string or null, "pending": string or null}

Scenario: GH55-AC6 Require a web session for account email changes
  Given the browser has no session
  When it calls status, set, remove or verify
  Then each call returns 401
```

```gherkin
Scenario: GH55-AC7 Issue a recovery link
  Given an account has a verified address and space under every limit
  When anyone posts the address in any letter case to /auth/email/recover
  Then the sender gets one message to that address with <origin>/recover-email#<code>
  And the account gets an invite with the code hash and a 20-minute lifetime
```

```gherkin
Scenario: GH55-AC8 Keep recovery responses uniform
  Given the address is verified, unknown, pending, invalid or belongs to an account at its limit
  When the client calls /auth/email/recover
  Then the server always returns 200 {"ok":true}
  And it sends any message only after responding so response time does not reveal account existence
```

```gherkin
Scenario: GH55-AC9 Add one passkey per recovery link
  Given I have a GH55-AC7 link
  When I register a passkey with its code
  Then my account has one more passkey and the browser gets the web session cookie
  And the server marks the invite used
  And another registration with that code gets 403 invite_invalid

Scenario: GH55-AC9 Reject an expired recovery link
  Given the recovery code is older than 20 minutes
  When I try to register a passkey
  Then the server returns 403 invite_invalid
```

```gherkin
Scenario: GH55-AC10 Keep only the latest recovery link
  Given two recovery requests target one account
  When the server processes both
  Then the first link's code gets 403 invite_invalid
  And even simultaneous requests leave only one working link
```

```gherkin
Scenario: GH55-AC11 Limit messages per account
  Given an account received 3 messages within the last hour
  When a fourth message is due
  Then the server sends nothing and creates no invite or address check
  And set returns 429 too_many_emails and recover replies as in GH55-AC8
```

```gherkin
Scenario: GH55-AC12 Limit requests per IP
  Given one IP made 5 recovery requests in the last hour
  When it submits a sixth request for any address
  Then the response is 429 with Retry-After
```

```gherkin
Scenario: GH55-AC13 Limit messages across the server
  Given the server sent ATODE_EMAIL_DAILY_MAX messages in the last 24 hours
  When another message is due
  Then the sender receives nothing and the log has one warning line without an address

Scenario: GH55-AC13 Reserve capacity for recovery
  Given address checks have used half the daily limit
  When the client asks for another address check
  Then set returns 429 too_many_emails regardless of recovery requests
```

```gherkin
Scenario: GH55-AC14 Disable email when no sender is configured
  Given all three sender settings are absent
  When the client calls the email routes
  Then status returns available: false
  And set, verify and recover return 503 email_off

Scenario: GH55-AC14 Reject an incomplete or unsafe sender configuration
  Given only some sender settings are present or production has ATODE_EMAIL_API_URL set
  When the server starts
  Then it stops with an error naming the variable without its value
```

```gherkin
Scenario: GH55-AC15 Send through Cloudflare
  Given the sender has a message
  When it posts JSON to /accounts/<id>/email/sending/send
  Then the request uses Authorization: Bearer <token>
  And the body has from.address, from.name "Atode", to, subject, text and html

Scenario: GH55-AC15 Report only the status and provider codes
  Given the sender calls Cloudflare
  When the response lacks status 200 with success: true or the call exceeds 10 seconds
  Then one warning line gives only the status and Cloudflare error codes
```

```gherkin
Scenario: GH55-AC16 Keep email data out of diagnostics
  Given the email flows ran
  When a test reads every line written by the server
  Then no log, warning, error text or trace span contains an email address, code or link
```

```gherkin
Scenario: GH55-AC17 Manage recovery email in the web app
  Given I am signed in and email is on
  When I open the account page
  Then "Recovery email" shows the verified address or "No address"
  And a pending address appears with "Open the link in the message"
  And "Save" calls set and "Remove" calls remove

Scenario: GH55-AC17 Explain disabled email
  Given the server has email off
  When I open the account page
  Then the section explains that this server sends no email
```

```gherkin
Scenario: GH55-AC18 Request a recovery link from the web app
  Given I am on /recover
  When I enter an address and select "Send link"
  Then every address gets the step 3 message
    | If an account has this address, we sent a link to it. The link works for 20 minutes. |
  And a 429 shows "Too many tries. Wait an hour, then try again."
```

```gherkin
Scenario: GH55-AC19 Open the verification page
  Given I open /verify-email#<code>
  When the page removes the code from the address and posts it
  Then success shows "Your recovery email is set."
  And failure shows "This link does not work. Set the address again on the account page."
  And without a session it shows "Sign in, then open the link in the message again."

Scenario: GH55-AC19 Open the recovery page
  Given I open /recover-email#<code>
  When the page removes the code from the address
  Then it shows "Make a new passkey"
  And after registration it opens / with the step 4 notice and both the passkey and device lists
  And a used or late code shows "This link does not work. Ask for a new one."
```

```gherkin
Scenario: GH55-AC20 Clean up email records
  Given the database has email_send and email_verification rows
  When the daily cleanup runs
  Then it deletes email_send rows older than one day and expired email_verification rows
```

```gherkin
Scenario: GH55-AC21 Recover a synthetic account locally
  Given the server has a Cloudflare API stub and Chrome has a virtual authenticator
  And I set an address for a synthetic account, verified it with the stub's link and signed out
  When I request a recovery link, open it and make a passkey
  Then I see the device list and reopening the same link fails in that run
```

```gherkin
Scenario: GH55-AC22 Verify deployed email delivery
  Given the deployed server has the owner's Cloudflare settings
  When a synthetic account requests recovery to a test inbox
  Then a real message arrives and its headers show SPF, DKIM and DMARC pass
  And the link works once and fails on second use

Scenario: GH55-AC22 Smoke test public recovery routes
  Given the server is deployed
  When I run mise run smoke
  Then /auth/email/recover returns 200 {"ok":true} for an address at example.invalid
  And /auth/email/status returns 401
```

```gherkin
Scenario: GH55-AC23 Document personal data and deployment
  Given recovery email is available
  When I read docs/privacy.md and docs/deployment.md
  Then the privacy page identifies email as personal data and explains why and where Atode stores it
  And it identifies Cloudflare as recipient and explains how to delete the address
  And the deployment page lists the owner's Cloudflare and shared/email.env steps
```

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
