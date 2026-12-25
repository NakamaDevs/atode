import 'package:puppeteer/puppeteer.dart';

/// Wait through the frame that follows keyboard or mouse activation.
Future<void> expectWebFocus(Page page, String selector) async {
  await page.waitForFunction(
    '(s) => document.activeElement.matches(s)',
    args: [selector],
    timeout: const Duration(seconds: 4),
  );
}

/// Follow the same site links as a signed-in reader (GH-133).
Future<void> openWebSettings(Page page) => _open(page, 'settings');

Future<void> openSavedLinks(Page page) => _open(page, 'links');

Future<void> _open(Page page, String name) async {
  await page.waitForSelector('main[aria-busy="false"]');
  if (await page.$OrNull('#menu-trigger') != null) {
    await page.click('#menu-trigger');
  }
  await page.waitForSelector('#nav-$name', visible: true);
  await page.click('#nav-$name');
  await page.waitForSelector('[data-test="$name"]', visible: true);
}
