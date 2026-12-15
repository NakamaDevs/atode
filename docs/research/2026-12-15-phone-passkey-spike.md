# Phone passkey origin for GH-22 (2026-12-15)

Issue: [#22](https://github.com/NakamaDevs/atode/issues/22).
Spec: [gh-22-mobile-sign-in.md](../specs/gh-22-mobile-sign-in.md), Part A
and GH22-AC1.

## Result

| Platform | Signed origin | Source |
|---|---|---|
| iOS (iPhone, Atode 0.6.1 build 7201 from TestFlight) | `https://atode.nakamadevs.com` | Production server log, 2026-12-15 07:46:48 UTC |
| Android | Not measured. Waits for the Play app (#67) | — |

The iOS app signs with the web origin of the relying party. It does not
send an app-specific origin. So `ATODE_IOS_PASSKEY_ORIGINS` gets
`https://atode.nakamadevs.com`.

## How the measurement ran

1. Production ran `0.13.0-ab35d22f9f88` with `ATODE_IOS_PASSKEY_ORIGINS`
   empty. The server then refuses each iOS sign-in. It logs the origin
   only after the signature verifies.
2. The owner signed in to the web app with GitHub in Safari on the iPhone
   (07:43:41 UTC), and added a passkey (07:44:20 UTC). The passkey is
   backup eligible and backed up, so it is a synced passkey.
3. In Atode 0.6.1, the owner opened the Sync screen and selected "Sign in
   with a passkey". The server logged:

   ```
   WARNING Passkey sign-in of atode-ios refused: the signed origin "https://atode.nakamadevs.com" is not in ATODE_IOS_PASSKEY_ORIGINS.
   WARNING Passkey sign-in refused: origin is not allowed
   ```

## The sign-in after the setting

The deploy of `0.14.0-1a04b67bfea1` set the origin. At 09:02:43 UTC the
owner signed in with the passkey in Atode 0.6.1. The server made the
device "iPhone app" (kind `atode-ios`, method `passkey`), and logged no
refusal.

## What failed first

The first try on 0.6.0 (6301) showed the iOS sheet "You don't have any
passwords or passkeys saved for this app", and the app showed "You stopped
the sign-in." Production had no passkey: the owner had a 1Password item
"Atode Passkey" for another site, which iOS did not offer for
`atode.nakamadevs.com`. iOS reports this case with the same
`ASAuthorizationError.canceled` as a cancel. Mobile 0.6.1 names the host in
that message (GH22-AC20).
