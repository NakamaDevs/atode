import 'package:puppeteer/puppeteer.dart';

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
