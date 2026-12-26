/// The list of the screenshot gallery (GH-46): one entry for each image in
/// `docs/screenshots/`. `mise run screenshots` captures every entry, and
/// `test/screenshots_test.dart` fails when the files and the list differ.
library;

import 'screenshot_text.dart';

/// A UI surface and the width of its images in CSS pixels, or in logical
/// pixels for a Flutter app.
enum Surface {
  popup('Chrome extension: popup', 360),
  options('Chrome extension: options page', 800),
  web('Web app', 1000),
  admin('Admin site', 1000),
  signIn('Sign-in page of a client', 600),
  desktop('Desktop app (macOS)', 1200, flutter: 'desktop'),
  mobile('Mobile app (iOS and Android)', 390, flutter: 'mobile');

  const Surface(this.title, this.width, {this.flutter});

  final String title;
  final int width;

  /// For a surface of a Flutter app, the folder of the app in `apps/`.
  /// A widget test draws its images (GH-66). Null for a browser surface.
  final String? flutter;
}

/// The device scale factor of every image.
const scale = 2;

/// One image of the gallery.
final class Shot {
  const Shot(
    this.file,
    this.surface,
    this.shows, {
    this.allowedHosts = const {},
  });

  /// The file name in `docs/screenshots/`.
  final String file;

  final Surface surface;

  /// One sentence that says what the image shows.
  final String shows;

  /// Hosts that this image may show although they are not placeholders.
  final Set<String> allowedHosts;

  /// Options explains where to configure shortcuts. This exact Chrome page
  /// is internal. Keep checking other URLs, including single-label hosts.
  List<String> checkText(String text) {
    final help = RegExp(r'(?<!\S)chrome://extensions/shortcuts(?=\.?(?:\s|$))');
    return privateText(
      surface == Surface.options ? text.replaceAll(help, ' ') : text,
      allowedHosts: allowedHosts,
    );
  }
}

const shots = [
  Shot(
    'extension-popup-empty.png',
    Surface.popup,
    'The popup after install: no links, and sync is off',
  ),
  Shot(
    'extension-popup-links.png',
    Surface.popup,
    'The popup with links, one of them read, after a good sync',
  ),
  Shot(
    'extension-popup-sync-waits.png',
    Surface.popup,
    'The popup after "too many requests" (429): the last links shown, and a save that waits',
  ),
  Shot(
    'extension-popup-account-full.png',
    Surface.popup,
    'The popup when the account on the server is full',
  ),
  Shot(
    'extension-popup-links-dark.png',
    Surface.popup,
    'The popup with links, in the dark color scheme',
  ),
  Shot(
    'extension-options-first-run.png',
    Surface.options,
    'The options page before setup, with the default server',
    // The options page suggests the public Atode server (GH31-AC7).
    allowedHosts: {'atode.nakamadevs.com'},
  ),
  Shot(
    'extension-options-token-refused.png',
    Surface.options,
    'The options page after the server refused the token',
  ),
  Shot(
    'extension-options-connected.png',
    Surface.options,
    'The options page after a good connection',
  ),
  Shot(
    'extension-options-connected-dark.png',
    Surface.options,
    'The options page after a good connection, in the dark color scheme',
  ),
  Shot('web-signed-out-light.png', Surface.web, 'The web app with no session'),
  Shot(
    'web-signed-out-dark.png',
    Surface.web,
    'The web app with no session, in the dark color scheme',
  ),
  Shot(
    'web-not-invited-light.png',
    Surface.web,
    'The web app after a GitHub account that is not invited tried to sign in',
  ),
  Shot(
    'web-signed-in-light.png',
    Surface.web,
    'The signed-in web app with saved links',
  ),
  Shot(
    'web-signed-in-dark.png',
    Surface.web,
    'The signed-in web app with saved links, in the dark color scheme',
  ),
  Shot(
    'web-add-device-light.png',
    Surface.web,
    'The token of a new device, shown once (a placeholder token)',
  ),
  Shot(
    'web-add-device-dark.png',
    Surface.web,
    'The token of a new device, in the dark color scheme',
  ),
  Shot(
    'web-revoke-confirm-light.png',
    Surface.web,
    'The confirmation before a device is revoked',
  ),
  Shot(
    'web-error-light.png',
    Surface.web,
    'The message for a new device with no name',
  ),
  Shot(
    'web-demo-light.png',
    Surface.web,
    'The offline demo of the web app, with its banner and its sample links',
  ),
  Shot(
    'admin-accounts-light.png',
    Surface.admin,
    'The admin site with the accounts, the invites, and the devices',
  ),
  Shot(
    'admin-accounts-dark.png',
    Surface.admin,
    'The admin site, in the dark color scheme',
  ),
  Shot(
    'sign-in-page-light.png',
    Surface.signIn,
    'The page where a person lets the Chrome extension sign in',
  ),
  Shot(
    'sign-in-page-dark.png',
    Surface.signIn,
    'The sign-in page of a client, in the dark color scheme',
  ),
  Shot(
    'desktop-sign-in-light.png',
    Surface.desktop,
    'The desktop app before sign-in',
  ),
  Shot(
    'desktop-sign-in-dark.png',
    Surface.desktop,
    'The desktop app before sign-in, in the dark color scheme',
  ),
  Shot(
    'desktop-links-light.png',
    Surface.desktop,
    'The desktop app with saved links, after a good sync',
  ),
  Shot(
    'desktop-links-dark.png',
    Surface.desktop,
    'The desktop app with saved links, in the dark color scheme',
  ),
  Shot(
    'desktop-details-light.png',
    Surface.desktop,
    'The desktop app with a search and the details of a link',
  ),
  Shot(
    'desktop-details-dark.png',
    Surface.desktop,
    'The desktop app with a search and the details of a link, in the dark '
        'color scheme',
  ),
  Shot(
    'desktop-save-light.png',
    Surface.desktop,
    'The dialog of the desktop app that saves a link',
  ),
  Shot(
    'desktop-save-dark.png',
    Surface.desktop,
    'The dialog of the desktop app that saves a link, in the dark color '
        'scheme',
  ),
  Shot(
    'desktop-settings-light.png',
    Surface.desktop,
    'The settings of the desktop app, with the local MCP server',
    // The set-up line names the path of the binary in the app bundle.
    allowedHosts: {'atode.app'},
  ),
  Shot(
    'desktop-settings-dark.png',
    Surface.desktop,
    'The settings of the desktop app, in the dark color scheme',
    allowedHosts: {'atode.app'},
  ),
  Shot(
    'mobile-empty-light.png',
    Surface.mobile,
    'The mobile app before the first share',
  ),
  Shot(
    'mobile-empty-dark.png',
    Surface.mobile,
    'The mobile app before the first share, in the dark color scheme',
  ),
  Shot(
    'mobile-links-light.png',
    Surface.mobile,
    'The mobile app with saved links, after a share and a good sync',
  ),
  Shot(
    'mobile-links-dark.png',
    Surface.mobile,
    'The mobile app with saved links, in the dark color scheme',
  ),
  Shot(
    'mobile-sync-light.png',
    Surface.mobile,
    'The sync screen of the mobile app before setup',
  ),
  Shot(
    'mobile-sync-dark.png',
    Surface.mobile,
    'The sync screen of the mobile app before setup, in the dark color scheme',
  ),
  Shot(
    'mobile-sync-connected-light.png',
    Surface.mobile,
    'The sync screen of the mobile app after a good connection',
  ),
  Shot(
    'mobile-sync-connected-dark.png',
    Surface.mobile,
    'The sync screen of the mobile app after a good connection, in the dark '
        'color scheme',
  ),
];

/// The entry for [file]. Throws [ArgumentError] for a file that is not in
/// the list, so the capture cannot write an image that the list lacks.
Shot shotFor(String file) => shots.firstWhere(
  (shot) => shot.file == file,
  orElse: () => throw ArgumentError.value(file, 'file', 'is not in the list'),
);

const _madeFromStart = '<!-- made-from:start -->';
const _madeFromEnd = '<!-- made-from:end -->';

/// The "Made from" block of a gallery [page]: the lines between its two
/// markers. Throws [FormatException] when the page has no block.
String madeFromOf(String page) {
  final start = page.indexOf('$_madeFromStart\n');
  final end = page.indexOf('\n$_madeFromEnd');
  if (start < 0 || end < start) {
    throw const FormatException('The gallery page has no "Made from" block.');
  }
  return page.substring(start + _madeFromStart.length + 1, end);
}

/// `docs/screenshots/README.md`. [madeFrom] names the commit and the
/// versions of the capture; all other lines come from [shots].
String galleryPage({required String madeFrom}) {
  final out = StringBuffer('''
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

$_madeFromStart
$madeFrom
$_madeFromEnd

Each image has a fixed width and a device scale factor of $scale. The
pages follow the color scheme of the system, so the main states have a light
and a dark image.
''');
  for (final surface in Surface.values) {
    final unit = surface.flutter == null ? 'CSS' : 'logical';
    out.write(
      '\n## ${surface.title}\n\nWidth: ${surface.width} $unit pixels.\n',
    );
    for (final shot in shots.where((shot) => shot.surface == surface)) {
      out.write('\n### `${shot.file}`\n\n![${shot.shows}](${shot.file})\n');
      out.write('\n${shot.shows}.\n');
    }
  }
  return '$out';
}
