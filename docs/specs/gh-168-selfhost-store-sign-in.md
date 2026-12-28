# GH-168 spec: "Sign in" of the Store build on a self-hosted server

Issue: [#168](https://github.com/NakamaDevs/atode/issues/168). Component:
`server` (its deploy files). Related: #113, #84, and #132.

## Problem

`deploy/selfhost/compose.yaml` allows only the extension ID of the GitHub
build. The server refuses "Sign in" of the Chrome Web Store build, which has
its own ID. Only a token works.

## Decision

The file allows both IDs, as `deploy/compose.yaml` does. Both IDs are public.
The image of the server does not change: 0.16.1 reads a list of IDs.

The owner of an existing server downloads the new `compose.yaml` and starts
again. The settings stay in `.env`.

## Acceptance criteria

```gherkin
Scenario: GH168-AC1 Sign in to a self-hosted server with the Store build
  Given a server that runs with the files in deploy/selfhost/
  When the extension ID of the Chrome Web Store starts a sign-in
  And the person allows it with a passkey
  Then the sign-in completes
```

```gherkin
Scenario: GH168-AC2 Keep the GitHub build working
  Given the same server
  When the extension ID of the GitHub build does the same
  Then the sign-in completes
```

```gherkin
Scenario: GH168-AC3 Refuse another extension
  Given the same server
  When an extension with another ID starts a sign-in
  Then the server refuses it
```

## Tests

- `scripts/test_selfhost_files.py` checks the two IDs and the guide.
- `mise run e2e:selfhost` checks AC1 to AC3 with Docker and Chrome. It goes
  through the sign-in page, the redirect, and the exchange of the code. Then
  it lists the links with the new token.

**Limit:** Chrome gives the Store ID only to the item from the Store. So the
test sends the requests of the extension, and it does not load the Store
build.
