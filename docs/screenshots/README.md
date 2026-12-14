# Screenshots

Each image here is made by `mise run screenshots`. Do not edit an image or
this page by hand. The list is `e2e/lib/screenshot_list.dart`.

The data is synthetic. The account is `demo`, the links are on `example.com`,
`example.org`, and `example.net`, and the server is a local one with a new
database. The capture changes three values in the page before it takes an
image: the server URL of the options page becomes
`https://atode.example.com/`, the token of a new device becomes a
placeholder, and the extension ID on the sign-in page becomes
`<extension id>`. `visible-text.txt` records the text of each image, and
`mise run verify` scans it.

<!-- made-from:start -->
Made on 2026-12-14 from commit `edd5395 (with local changes)`:

- Chrome extension 0.10.0
- Web app 0.4.0
- Admin app 0.2.0
- Server 0.11.0
- Chrome/158.0.8127.108
<!-- made-from:end -->

Each image has a fixed width and a device scale factor of 2. The
pages follow the color scheme of the system, so the main states have a light
and a dark image.

## Chrome extension: popup

Width: 360 CSS pixels.

### `extension-popup-empty.png`

![The popup after install: no links, and sync is off](extension-popup-empty.png)

The popup after install: no links, and sync is off.

### `extension-popup-links.png`

![The popup with links, one of them read, after a good sync](extension-popup-links.png)

The popup with links, one of them read, after a good sync.

### `extension-popup-sync-waits.png`

![The popup while sync waits after "too many requests" (429)](extension-popup-sync-waits.png)

The popup while sync waits after "too many requests" (429).

### `extension-popup-account-full.png`

![The popup when the account on the server is full](extension-popup-account-full.png)

The popup when the account on the server is full.

### `extension-popup-links-dark.png`

![The popup with links, in the dark color scheme](extension-popup-links-dark.png)

The popup with links, in the dark color scheme.

## Chrome extension: options page

Width: 800 CSS pixels.

### `extension-options-first-run.png`

![The options page before setup, with the default server](extension-options-first-run.png)

The options page before setup, with the default server.

### `extension-options-token-refused.png`

![The options page after the server refused the token](extension-options-token-refused.png)

The options page after the server refused the token.

### `extension-options-connected.png`

![The options page after a good connection](extension-options-connected.png)

The options page after a good connection.

### `extension-options-connected-dark.png`

![The options page after a good connection, in the dark color scheme](extension-options-connected-dark.png)

The options page after a good connection, in the dark color scheme.

## Web app

Width: 1000 CSS pixels.

### `web-signed-out-light.png`

![The web app with no session](web-signed-out-light.png)

The web app with no session.

### `web-signed-out-dark.png`

![The web app with no session, in the dark color scheme](web-signed-out-dark.png)

The web app with no session, in the dark color scheme.

### `web-not-invited-light.png`

![The web app after a GitHub account that is not invited tried to sign in](web-not-invited-light.png)

The web app after a GitHub account that is not invited tried to sign in.

### `web-signed-in-light.png`

![The web app with devices and saved links, one device revoked](web-signed-in-light.png)

The web app with devices and saved links, one device revoked.

### `web-signed-in-dark.png`

![The web app with devices and saved links, in the dark color scheme](web-signed-in-dark.png)

The web app with devices and saved links, in the dark color scheme.

### `web-add-device-light.png`

![The token of a new device, shown once (a placeholder token)](web-add-device-light.png)

The token of a new device, shown once (a placeholder token).

### `web-add-device-dark.png`

![The token of a new device, in the dark color scheme](web-add-device-dark.png)

The token of a new device, in the dark color scheme.

### `web-revoke-confirm-light.png`

![The confirmation before a device is revoked](web-revoke-confirm-light.png)

The confirmation before a device is revoked.

### `web-error-light.png`

![The message for a new device with no name](web-error-light.png)

The message for a new device with no name.

## Admin site

Width: 1000 CSS pixels.

### `admin-accounts-light.png`

![The admin site with the accounts, the invites, and the devices](admin-accounts-light.png)

The admin site with the accounts, the invites, and the devices.

### `admin-accounts-dark.png`

![The admin site, in the dark color scheme](admin-accounts-dark.png)

The admin site, in the dark color scheme.

## Sign-in page of a client

Width: 600 CSS pixels.

### `sign-in-page-light.png`

![The page where a person lets the Chrome extension sign in](sign-in-page-light.png)

The page where a person lets the Chrome extension sign in.

### `sign-in-page-dark.png`

![The sign-in page of a client, in the dark color scheme](sign-in-page-dark.png)

The sign-in page of a client, in the dark color scheme.
