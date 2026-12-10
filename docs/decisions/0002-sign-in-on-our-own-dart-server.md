# ADR 0002: sign-in on our own Dart server, with passkeys first

Status: accepted by the owner, 2026-12-10. The owner decided the parts
under "Decided" in the words below, and accepted the parts under
"Proposed" on [#53](https://github.com/NakamaDevs/atode/issues/53) with
"#53 all recommended".
Replaces: [ADR 0001](0001-client-sign-in-build-or-buy.md) (WorkOS AuthKit),
which the owner rejected.
Spec: [gh-53-client-sign-in.md](../specs/gh-53-client-sign-in.md).
Token model: [#54](https://github.com/NakamaDevs/atode/issues/54).

## Context

ADR 0001 gave sign-in to a hosted vendor, because the owner wanted little
upkeep and Google and Apple sign-in later. On 2026-12-10 the owner
reversed it and set new rules. The owner's words, from #27, #53, and #54:

- "I would never EVER want to use WorkOS AuthKit, let's cancel that ticket
  and redo it."
- On Better Auth: "I don't see anything better about it".
- "I really don't like cookie based auth", "specially for the mobile apps".
- "let's actually plan passkey being the default for users" and "github
  for the admin site, for myself".
- "I might still have github as another option on the user side though".
- "keep the HttpOnly cookie for the web app".
- "what I hated the most of GoodLinks was that i had to login multiple
  times".

## Decided (owner, 2026-12-10)

1. **Our own Dart server does sign-in.** No auth vendor and no second auth
   service.
2. **Passkeys are the default sign-in for users**, with the relying party
   `atode.nakamadevs.com`.
3. **GitHub sign-in stays** as a second option for users, and as the
   sign-in of the admin site (#13) for the owner.
4. **The web app keeps the M8 `HttpOnly` session cookie.** Every other
   client gets a bearer device token.
5. **A person signs in one time for each device.** #54 owns that model:
   opaque tokens in our own tables, no JWT, and an idle rule.

## Proposed in the #53 spec, and accepted (owner, 2026-12-10)

1. The WebAuthn relying-party code is our own, in the server, on `cbor`
   and `pointycastle`. It is not the Serverpod passkey provider.
2. Native clients sign in through a browser hand-off on our host: an
   authorize request, the sign-in page, a consent step, and a one-time code
   with PKCE. The iOS and Android apps use the passkey APIs of the system.
3. A new person needs an invite link from the admin site.
4. No password and no email. Recovery is a second passkey, the GitHub
   link, a saved recovery code, and a recovery invite from the owner.
5. No native Apple or Google sign-in now.

## Options

Facts come from each project's own docs and source, read on 2026-12-10.
The #53 spec has the full evidence and the links.

### WorkOS AuthKit, or another hosted vendor: rejected

ADR 0001 has the comparison. The owner rejected it in the words above. A
vendor also cannot be the passkey relying party for
`atode.nakamadevs.com` without its own domain setup, and its sessions are
its own, not rows in our tables.

### Better Auth: rejected

The owner's words: "I don't see anything better about it". The evaluation:

- It is "a framework-agnostic, universal authentication and authorization
  framework for TypeScript"
  ([introduction](https://better-auth.com/docs/introduction)). We found no
  Dart and no Serverpod entry in its docs index. So it would run as a
  second service, in a JavaScript runtime, beside the Dart server.
- "Better Auth requires the following tables to be present in the
  database": `user`, `session`, `account`, `verification`, and plugins add
  more ([database](https://better-auth.com/docs/concepts/database)). That
  is a second user model beside M8's `account`, `client`, and `api_token`.
- "Better Auth manages session using a traditional cookie-based session
  management", with 7 days by default
  ([sessions](https://better-auth.com/docs/concepts/session-management)).
  Bearer tokens are a plugin, with this warning: "Use this cautiously ...
  Improper implementation could easily lead to security vulnerabilities"
  ([bearer](https://better-auth.com/docs/plugins/bearer)). The owner wants
  bearer tokens as the main model for native clients.
- What it does have: GitHub, Google, and Apple, sign-in with a native ID
  token, an OAuth 2.1 provider plugin with PKCE and loopback ports, and a
  device flow plugin. The provider pages carry no stable or beta label.
  The license is MIT. The newest release is v1.7.30 (2026-12-07); v1.7.29
  (2026-11-28) is the newest that is 7 days old.
- We did not examine its passkey plugin.

So it would add a runtime, a service, and a user model, to get provider
code that the owner now leans away from.

### The Serverpod auth module: not now

It is Dart, so the owner's rule allows it. `serverpod_auth_idp_server`
exists for 3.4.13 and for 4.x. It has email, Google, Apple, GitHub, and an
experimental passkey provider. Its passkey code (the package
`passkeys_server` 1.0.0) does not check the origin, the type, the user
presence and user verification flags, or the counter, and it has no
sign-up and no list or delete. It has no hand-off for an extension or a
loopback client, and its sign-up hook does not get the identity. Its token
managers are JWT with a delayed revoke, or server sessions with no
rotation. We would still write passkeys, the hand-off, the allowlist, and
the device list, and we would carry a second user model.

Look again when the passkey provider is no longer experimental and does
the checks of WebAuthn Level 3 sections 7.1 and 7.2.

### Our own code: chosen

M8 already has the accounts, the clients, the tokens, the GitHub flow, and
the web session. The new parts are a WebAuthn check with `none`
attestation, invites, a recovery code, and the hand-off from the first #27
draft. The server needs two small packages and no secret key for
passkeys.

## Consequences

- We own the security of the WebAuthn check. The spec asks for one test
  for each refusal, a second independent check in the spike, and real
  devices before the release.
- No vendor terms, no vendor outage, and no data outside our database.
  Atode stores no email address and no password.
- The relying party ID is permanent. Passkeys ship only after the host
  move (#31).
- Google and Apple sign-in are no longer "configuration". If the owner
  wants them, they are Part G of the spec, with the owner steps at Apple
  and Google.
- The remote MCP authorization (#51) is not decided here. The hand-off
  uses standard OAuth routes, so #51 can add to them.
- The specs and code comments that name AuthKit need new text when their
  work starts: `docs/specs/gh-34-cli.md` (GH34-AC3, AC4, AC18, AC19),
  `docs/specs/gh-39-goodlinks-import.md`, `docs/specs/gh-13-admin-site.md`,
  and three comments in `packages/atode_cli`.
