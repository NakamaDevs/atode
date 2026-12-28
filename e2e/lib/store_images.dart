/// The Chrome Web Store images (GH84-AC6): the list, the page that puts a
/// capture of the real extension next to a headline, and the checks.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'screenshot_text.dart';

/// The folder of the images, from the repository root.
const storeImagesFolder = 'apps/chrome_extension/store/images';

/// The text that each image shows, for the checks.
const storeTextFile = 'visible-text.txt';

/// What the picture part of an image shows.
enum StorePicture { popup, savedTabs, sessions, options, popupDark, none }

/// One image of the Store listing. The order of [storeImages] is the order
/// of the upload.
final class StoreImage {
  const StoreImage(
    this.file, {
    required this.width,
    required this.height,
    required this.headline,
    required this.picture,
    this.dark = false,
  });

  final String file;
  final int width;
  final int height;

  /// The one line of text. `listing.md` names the source of each claim.
  final String headline;
  final StorePicture picture;
  final bool dark;

  bool get isScreenshot => width == 1280;
}

const storeImages = [
  StoreImage(
    'screenshot-1-save-this-page.png',
    width: 1280,
    height: 800,
    headline: 'Save the page you are on and read it later',
    picture: StorePicture.popup,
  ),
  StoreImage(
    'screenshot-2-save-all-tabs.png',
    width: 1280,
    height: 800,
    headline: 'Save all tabs of a window as one session',
    picture: StorePicture.savedTabs,
  ),
  StoreImage(
    'screenshot-3-sessions.png',
    width: 1280,
    height: 800,
    headline: 'Open a session again in a new window',
    picture: StorePicture.sessions,
  ),
  StoreImage(
    'screenshot-4-data.png',
    width: 1280,
    height: 800,
    headline: 'See what Atode sends before you sign in',
    picture: StorePicture.options,
  ),
  StoreImage(
    'screenshot-5-dark.png',
    width: 1280,
    height: 800,
    headline: 'Light or dark, like your system',
    picture: StorePicture.popupDark,
    dark: true,
  ),
  StoreImage(
    'promo-small-440x280.png',
    width: 440,
    height: 280,
    headline: 'Read it later',
    picture: StorePicture.none,
  ),
  StoreImage(
    'promo-marquee-1400x560.png',
    width: 1400,
    height: 560,
    headline: 'Save the page you are on and read it later',
    picture: StorePicture.popup,
  ),
];

/// The server that the options page suggests. No other real host can show.
const _allowedHosts = {'atode.nakamadevs.com'};

/// What [text] holds that a Store image must not show: private text, or
/// the name of a local build (#131).
List<String> storeTextFindings(String text) => [
  ...privateText(
    text.replaceAll('chrome://extensions/shortcuts', ''),
    allowedHosts: _allowedHosts,
  ),
  if (RegExp(r'\bdev\b', caseSensitive: false).hasMatch(text))
    'the name of a local build',
];

/// Whether [png] can hold transparency: an alpha channel or a `tRNS` chunk.
/// Throws [FormatException] for other data.
bool pngHasAlpha(Uint8List png) {
  pngSize(png);
  if (png.length < 33) throw const FormatException('The IHDR is too short.');
  final data = ByteData.sublistView(png);
  // The color types 4 and 6 have an alpha channel.
  if (png[25] & 4 != 0) return true;
  for (var at = 8; at + 8 <= png.length;) {
    final type = ascii.decode(png.sublist(at + 4, at + 8), allowInvalid: true);
    if (type == 'tRNS') return true;
    if (type == 'IDAT' || type == 'IEND') return false;
    at += 12 + data.getUint32(at);
  }
  return false;
}

/// The page of [image]. It uses `atode.css` and the icon of the build, next
/// to it, and [picture], the file of the capture, at its own pixel size.
String storeImagePage(StoreImage image, {String? picture}) {
  const escape = HtmlEscape();
  final layout = image.isScreenshot
      ? 'screenshot'
      : image.picture == StorePicture.none
      ? 'small'
      : 'marquee';
  return '''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${escape.convert(image.file)}</title>
<link rel="stylesheet" href="atode.css">
<style>
html, body { width: ${image.width}px; height: ${image.height}px; overflow: hidden; background: var(--nav-strip); }
body { display: flex; align-items: center; color: var(--nav-ink); }
.words { flex: 1; min-width: 0; }
.name { display: flex; align-items: center; gap: 16px; font-weight: 600; letter-spacing: -0.01em; }
.line { margin: 0; font-weight: 600; letter-spacing: -0.02em; line-height: 1.15; text-wrap: balance; }
.shot { flex: none; display: block; border-radius: 14px; outline: 1px solid var(--nav-line); box-shadow: 0 12px 32px rgb(0 0 0 / 16%); }
.screenshot { gap: 64px; padding: 0 72px; }
.screenshot .name { margin-bottom: 28px; font-size: 30px; }
.screenshot .name img { width: 56px; }
.screenshot .line { font-size: 50px; }
.screenshot.options { gap: 48px; padding: 0 56px; }
.screenshot.options .line { font-size: 40px; }
.marquee { gap: 80px; padding: 0 112px; }
.marquee .name { margin-bottom: 24px; gap: 22px; font-size: 64px; }
.marquee .name img { width: 88px; }
.marquee .line { color: var(--nav-subtle); font-size: 36px; font-weight: 500; line-height: 1.3; }
.marquee .shot { align-self: flex-start; margin-top: 56px; }
.small { justify-content: center; text-align: center; }
.small .name { justify-content: center; font-size: 52px; }
.small .name img { width: 80px; }
.small .line { margin-top: 16px; color: var(--nav-subtle); font-size: 24px; font-weight: 500; }
</style>
</head>
<body class="$layout ${image.picture.name}">
<div class="words">
<div class="name"><img src="icons/atode-128.png" alt="">Atode</div>
<p class="line">${escape.convert(image.headline)}</p>
</div>
${picture == null ? '' : '<img class="shot" src="$picture" alt="">'}
</body>
</html>
''';
}
