# GH-102 spec: one link for one YouTube page

Issue: [#102](https://github.com/NakamaDevs/atode/issues/102), from Kei
(`kei-kusanagi`). Release: `chrome-extension-v0.15.0`. The rule is in
`atode_core`, so each other component gets it in its next release.

## Goal

A YouTube page is one link, also when YouTube changes a parameter that does
not select the page. A parameter that selects the page stays in the key.

## What `ybp` is

Measured on 2026-12-21 with `curl`, signed out, on `www.youtube.com`. No
public Google document describes `ybp`. The value is a base64 protobuf. One
value of YouTube's own links holds the words `student` and `unlimited`, which
name a plan and a product. YouTube names the page itself in
`<link rel="canonical">`:

| Address | Canonical address |
|---|---|
| `/premium/student` with no `ybp`, or with each of 4 values, one for the family plan | `/premium/student` |
| `/premium/family?ybp=<student>` | `/premium/family` |
| `/premium` | `/premium` |
| `/premium?ybp=<student>` | `/premium/student` |
| `/premium?ybp=<family>` | `/premium/family` |
| `/watch?v=<id>` with `ybp`, `pp`, `si`, `feature`, and `ab_channel` | `/watch?v=<id>` |

So on `/premium/<plan>` the path selects the page and `ybp` does not. On
`/premium` alone, `ybp` can select the plan.

## Decisions

1. **The rule is in `normalizeUrl`.** Each client, the MCP server, and the
   CLI make the key there. The server keeps one link for each account and
   key. So no second rule exists.
2. **`ybp` goes only from `/premium/<plan>`** on a YouTube host. It stays on
   `/premium`, `/premiumlite`, and each other path.
3. **`si`, `pp`, `feature`, and `ab_channel` go from each YouTube address.**
   `si` names a share. `pp` and `feature` name where the click came from.
   `ab_channel` repeats the channel name of a video. The ClearURLs rules for
   YouTube also remove `si`, `pp`, and `feature`.
4. **A YouTube host** is `youtube.com`, a subdomain of it, or `youtu.be`. On
   another host these names can select content, so they stay.
5. **The stored address does not change.** `url` keeps each parameter of the
   first save. Atode refuses no link.
6. **The server keeps the key that a client sends.** A client finds its link
   by that key. A client of before this rule still sends the old key, so it
   can still add a second link until its update.
7. **A restore keeps the old keys working (#72).** A backup of before this
   rule has articles under the old key. The restore finds the link of such
   an article by the record that has the same old key. When the account has
   a link under the old key and none under the new one, the restore uses
   the old key, so it adds no second link.

## Acceptance criteria

```gherkin
Scenario: GH102-AC1 One key for each ybp of a plan page
  Given https://www.youtube.com/premium/student with no ybp and with two different values of ybp
  When Atode makes the key of each address
  Then the three keys are https://www.youtube.com/premium/student
```

Proof: `atode_core` unit test.

```gherkin
Scenario: GH102-AC2 Keep a ybp that can select the page
  Given https://www.youtube.com/premium with two different values of ybp
  When Atode makes the key of each address
  Then the two keys are different
```

Proof: `atode_core` unit test.

```gherkin
Scenario: GH102-AC3 Drop the share and click parameters of YouTube
  Given a video address with si, pp, feature, and ab_channel, on www.youtube.com, m.youtube.com, or youtu.be
  When Atode makes its key
  Then the key has none of them
  And it keeps v, list, index, and t
```

Proof: `atode_core` unit test.

```gherkin
Scenario: GH102-AC4 Keep the same names on another host
  Given https://example.com/premium/student?ybp=1&si=2&pp=3&feature=4&ab_channel=5
  And the hosts notyoutube.com and youtube.com.example.com
  When Atode makes the key
  Then the key keeps each parameter
```

Proof: `atode_core` unit test.

```gherkin
Scenario: GH102-AC5 One link on the server
  Given an account with the link /premium/student?ybp=one
  When a client saves /premium/student?ybp=two
  Then the server says that the link exists
  And the account has one link, with the address of the first save
```

Proof: server integration test.

```gherkin
Scenario: GH102-AC6 One entry in the panel
  Given the extension connected to a server
  When the person saves /premium/student with three different values of ybp
  Then the second and the third save say that the link exists
  And the panel shows one entry
```

Proof: E2E.

```gherkin
Scenario: GH102-AC7 Restore a backup with an old key
  Given a backup with a link and its article under a key that still has si
  When a person restores it to an empty account
  Then the account has the link under the new key, with its article
  And a restore to an account that has the link under the old key adds no link
```

Proof: `atode_backup` unit test.

## Limits

- Links that are stored already do not change. Kei's three entries stay
  until a person archives or deletes them.
- A link that has an old key gets a second entry one time, when a person
  saves it again. #122 gives the stored links their new keys.
