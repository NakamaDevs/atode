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

Headless Chrome makes the images of the extension, the web app, the admin
site, and the sign-in page. Widget tests of the Flutter apps draw the
images of the desktop app and the mobile app from the code of the apps
(`e2e/capture/flutter/`). Those images have no window frame, no status
bar, and no keyboard. The mobile app has the same screens on iOS and on
Android, so it has one set of images. Its server in these tests is not
real: `https://atode.example/` or `https://atode.example.com/`.

The images show the commit below, released or not. Each component line
gives the version in its pubspec and its state: `released`, `with changes
after the release`, or `not released yet` (#90).

<!-- made-from:start -->
Made on 2026-12-25 from commit `1a95d65e`:

- Chrome extension 0.15.0, with changes after the release
- Web app 0.7.0, with changes after the release
- Admin app 0.2.0, with changes after the release
- Server 0.16.1, released
- Desktop app 0.12.0, not released yet
- Mobile app 0.8.0, not released yet
- Chrome/159.0.8154.113
- Flutter 3.50.2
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

![The popup after "too many requests" (429): the last links shown, and a save that waits](extension-popup-sync-waits.png)

The popup after "too many requests" (429): the last links shown, and a save that waits.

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

![The signed-in web app with saved links](web-signed-in-light.png)

The signed-in web app with saved links.

### `web-signed-in-dark.png`

![The signed-in web app with saved links, in the dark color scheme](web-signed-in-dark.png)

The signed-in web app with saved links, in the dark color scheme.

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

### `web-demo-light.png`

![The offline demo of the web app, with its banner and its sample links](web-demo-light.png)

The offline demo of the web app, with its banner and its sample links.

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

## Desktop app (macOS)

Width: 1200 logical pixels.

### `desktop-sign-in-light.png`

![The desktop app before sign-in](desktop-sign-in-light.png)

The desktop app before sign-in.

### `desktop-sign-in-dark.png`

![The desktop app before sign-in, in the dark color scheme](desktop-sign-in-dark.png)

The desktop app before sign-in, in the dark color scheme.

### `desktop-links-light.png`

![The desktop app with saved links, after a good sync](desktop-links-light.png)

The desktop app with saved links, after a good sync.

### `desktop-links-dark.png`

![The desktop app with saved links, in the dark color scheme](desktop-links-dark.png)

The desktop app with saved links, in the dark color scheme.

### `desktop-details-light.png`

![The desktop app with a search and the details of a link](desktop-details-light.png)

The desktop app with a search and the details of a link.

### `desktop-details-dark.png`

![The desktop app with a search and the details of a link, in the dark color scheme](desktop-details-dark.png)

The desktop app with a search and the details of a link, in the dark color scheme.

### `desktop-save-light.png`

![The dialog of the desktop app that saves a link](desktop-save-light.png)

The dialog of the desktop app that saves a link.

### `desktop-save-dark.png`

![The dialog of the desktop app that saves a link, in the dark color scheme](desktop-save-dark.png)

The dialog of the desktop app that saves a link, in the dark color scheme.

### `desktop-settings-light.png`

![The settings of the desktop app, with the local MCP server](desktop-settings-light.png)

The settings of the desktop app, with the local MCP server.

### `desktop-settings-dark.png`

![The settings of the desktop app, in the dark color scheme](desktop-settings-dark.png)

The settings of the desktop app, in the dark color scheme.

## Mobile app (iOS and Android)

Width: 390 logical pixels.

### `mobile-empty-light.png`

![The mobile app before the first share](mobile-empty-light.png)

The mobile app before the first share.

### `mobile-empty-dark.png`

![The mobile app before the first share, in the dark color scheme](mobile-empty-dark.png)

The mobile app before the first share, in the dark color scheme.

### `mobile-links-light.png`

![The mobile app with saved links, after a share and a good sync](mobile-links-light.png)

The mobile app with saved links, after a share and a good sync.

### `mobile-links-dark.png`

![The mobile app with saved links, in the dark color scheme](mobile-links-dark.png)

The mobile app with saved links, in the dark color scheme.

### `mobile-sync-light.png`

![The sync screen of the mobile app before setup](mobile-sync-light.png)

The sync screen of the mobile app before setup.

### `mobile-sync-dark.png`

![The sync screen of the mobile app before setup, in the dark color scheme](mobile-sync-dark.png)

The sync screen of the mobile app before setup, in the dark color scheme.

### `mobile-sync-connected-light.png`

![The sync screen of the mobile app after a good connection](mobile-sync-connected-light.png)

The sync screen of the mobile app after a good connection.

### `mobile-sync-connected-dark.png`

![The sync screen of the mobile app after a good connection, in the dark color scheme](mobile-sync-connected-dark.png)

The sync screen of the mobile app after a good connection, in the dark color scheme.
