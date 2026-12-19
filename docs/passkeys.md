# Sign in to Atode with a passkey

Atode has no password. You sign in with a passkey, or with GitHub as a
second way. This page is for people who use Atode. The page for client
authors is [client-sign-in.md](client-sign-in.md).

## What a passkey is

A passkey is a key that your device makes for one site. The device keeps
the private part. To sign in, you unlock the device: a fingerprint, your
face, or the password of the device. Nothing that you type goes to Atode,
so a false page cannot steal it.

A password manager can keep the passkey and sync it: iCloud Keychain,
Google Password Manager, 1Password, and others. Then the passkey works on
each device that has that password manager.

## Make an account

1. The owner of the server makes an invite link in the admin site and
   sends it to you. The link works one time, for 7 days.
2. Open the link. Enter your name and select "Make a passkey".
3. Your device asks you to save the passkey. Agree.
4. The page shows a recovery code, one time. Save it in a safe place, for
   example a password manager or on paper.

You are signed in. Open the same server later and select "Sign in with a
passkey".

You can also use the invite in the sign-in window of a client, for example
the Chrome extension:

1. Select "Sign in" in the client. The sign-in window opens.
2. Open "Have an invite? Make an account". Paste the invite link or its
   code, enter your name, and select "Make a passkey".
3. Save the recovery code. Then select "I saved the code. Continue".
4. Select "Allow". The client is signed in.

Finish in 5 minutes: some clients, such as the command line, stop waiting
then. If that happens after step 2, or if you close the window, your account
and your passkey are there. Start again in the client and select "Allow with
a passkey".

"Sign in with GitHub" makes an account only for a person that the owner of
the server put on the list of the server.

## Add a second passkey

A second passkey is the best protection against a lost device.

1. Sign in to the web app.
2. Under "Sign-in", select "Add a passkey".
3. Give each passkey a name that you know, for example "MacBook" or
   "YubiKey". Select "Rename" for that.

An account can have 20 passkeys. "Delete" removes a passkey from the
account. The last way to sign in cannot be deleted. Delete the passkey in
your device or password manager too; Atode cannot do that.

## Sign in on a computer with your phone

When the computer has no passkey for Atode, the browser can use the
passkey on your phone:

1. Select "Sign in with a passkey".
2. In the browser dialog, select the phone or "another device". The
   browser shows a QR code.
3. Scan the code with the camera of the phone, and unlock the phone.

The phone and the computer must have Bluetooth on. They do not pair, and
the passkey stays on the phone.

## Sign in the extension, the command line, and other clients

A client opens the sign-in page of the server in the browser. The page
names the client, for example "Chrome extension" and "Chrome on macOS".

- Select "Allow with a passkey" and unlock the device. This is the sign-in
  and the permission in one step.
- Or select "Sign in with GitHub". Then a second page asks "Allow" or
  "Deny".

Only continue if you started the sign-in on your own computer. The client
then shows in the device list of the web app, with "Revoke".

## Add GitHub as a second way

Under "Sign-in", select "Add GitHub sign-in" and sign in to GitHub. Then
"Sign in with GitHub" opens the same account. A GitHub account can open one
Atode account only.

## The recovery code

The recovery code has 20 characters in 4 groups. It lets you make one new
passkey when you have no passkey left:

1. Open `<server>/recover`, or select "Lost your passkey?" on the sign-in
   page.
2. Enter the code, then make a new passkey.
3. The page shows a new recovery code. The old one does not work any more.

"Make a new recovery code" under "Sign-in" replaces the code at any time.
Atode keeps only a hash of the code, so nobody can show you the code again.

## The recovery email

Under "Recovery email" on the account page, enter your address and select
"Save". Atode sends a message to the address. Open the link in the message
in 60 minutes or less, in a browser where you are signed in to Atode. The
address counts only after that. "Remove" deletes
the address.

When you have no passkey left:

1. Open `<server>/recover`, enter the address, and select "Send link". The
   page shows the same text for every address.
2. Open the link in the message in 20 minutes or less. It works one time.
   A new link ends the links before it.
3. Select "Make a new passkey". You are then signed in.
4. Look at the lists of passkeys and devices. Remove each one that you
   lost.

A person who can read your mailbox can get into your account this way. Use
an address that only you read. [The privacy note](privacy.md) says what
Atode keeps.

Some servers send no email. Then the account page says so.

## No passkey, no GitHub, no recovery code, and no recovery email

Ask the owner of the server. The owner makes a recovery invite for your
account in the admin site. Open that link, enter your name, and make a new
passkey. The name on the account does not change. Your links and devices
stay.

## Limits

- Atode asks every passkey to verify the user. A security key with no PIN
  and no fingerprint reader does not work.
- After too many wrong codes or failed sign-ins from one network address,
  the server answers "Too many tries" for some minutes.
- The sign-in with a real authenticator, with a phone and a QR code, and
  from a phone app is checked by hand, not by an automatic test. The phone
  apps are [issue 22](https://github.com/NakamaDevs/atode/issues/22).
