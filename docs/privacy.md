# Privacy: what Atode keeps about a person

This note lists the personal data on an Atode server. It is for the owner
of a server and for the people who use it.

## The recovery email (#55)

| Question | Answer |
|---|---|
| What | One email address for each account that set one |
| Why | Only to send two kinds of message: the check of the address, and the one-use recovery link |
| Where | The `account` table (`email`, `emailVerifiedAt`), and the `email_verification` table while an address waits for its check |
| Who else gets it | Cloudflare Email Service, which delivers the message. It gets the address and the text of each message |
| How long | Until the person removes it, or the account is deleted. An address that waits for its check goes after 60 minutes, at the next daily cleanup |
| How to delete it | "Remove" under "Recovery email" on the account page |

More facts:

- The address is optional. An account works with no address.
- The server never writes an address, a code, or a link to a log.
- The `email_send` table counts the messages for the limits. It holds the
  account and the time, and no address. Its rows go after one day.
- A recovery request gets the same answer for every address. So a person
  cannot learn from Atode if an address has an account.
- The messages have no tracking and no remote content.
- Cloudflare can keep sent messages for about seven days ("Email preview").
  The owner turns this off for the sending domain. See
  [the deployment guide](deployment.md#owner-step-cloudflare-email-service).

## Other data of an account

- A display name that the person typed, or the GitHub login and the numeric
  GitHub user id.
- The public keys of the passkeys. A passkey holds no biometric data: the
  fingerprint or the face stays on the device.
- The saved links, and the names of the devices.
- The M9 rate limits keep client IP addresses in memory only, for some
  minutes. The limit of recovery requests keeps them for one hour, in
  memory only.

## Deletion and export

A person can download all their data and delete their account on
`/delete-account`. See [data ownership](data-ownership.md#delete-your-account)
for the content of the export and for the copies that stay for some time.
