/// GH48-AC10: the admin site and the passkey sign-in of the Aspire
/// development stack.
///
/// `python scripts/dev_stack.py check` runs this file against a running
/// stack. It is not in `scenarios/`, so `mise run e2e` does not run it: the
/// E2E checks must not need Aspire (GH35-AC8).
///
/// `ATODE_DEV_SERVER_URL` is the server URL of the stack, and
/// `ATODE_DEV_ADMIN_URL` its admin URL. Chrome's virtual authenticator
/// answers for the person. The test never prints the invite link or the
/// recovery code.
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

String need(String name) {
  final value = Platform.environment[name] ?? '';
  if (value.isEmpty) {
    throw StateError(
      '$name is not set. Run this test with '
      '`python scripts/dev_stack.py check`.',
    );
  }
  return value;
}

void main() {
  late final String serverUrl;
  late final String adminUrl;
  late Browser browser;

  setUpAll(() async {
    serverUrl = need('ATODE_DEV_SERVER_URL');
    adminUrl = need('ATODE_DEV_ADMIN_URL');
    browser = await puppeteer.launch(
      executablePath: ExtensionHarness.chromePath(),
      headless: true,
    );
  });

  tearDownAll(() => browser.close());

  Future<String> text(Page page, String selector) async =>
      (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

  Future<void> click(Page page, String selector) async {
    await page.waitForSelector(selector, visible: true);
    await page.click(selector);
  }

  test('GH48-AC10: the admin site signs in through the stub GitHub, and a '
      'new person signs in to the web app with a passkey', () async {
    // The admin site, signed in as the stack owner through the stub.
    final admin = await (await browser.createIncognitoBrowserContext())
        .newPage();
    await admin.goto(adminUrl, wait: Until.networkIdle);
    await admin.waitForSelector('[data-action="sign-in"]', visible: true);
    await Future.wait([
      admin.waitForNavigation(wait: Until.networkIdle),
      admin.click('[data-action="sign-in"]'),
    ]);
    await admin.waitForSelector('[data-test="invites"]');
    final note = 'Dev check ${DateTime.now().millisecondsSinceEpoch}';
    await admin.type('[data-test="invite-note"]', note);
    await click(admin, '[data-action="create-invite"]');
    await admin.waitForSelector('[data-test="invite-link"]');
    final link = (await text(admin, '[data-test="invite-link"]')).trim();
    // Compare without a matcher that prints the link on failure.
    expect(
      Uri.parse(link).origin == Uri.parse(serverUrl).origin,
      isTrue,
      reason: 'The invite link is not on the server URL of the stack.',
    );
    stdout.writeln(
      'GH48-AC10 the admin site signed in as the stack owner and made an '
      'invite on ${Uri.parse(link).origin}',
    );

    // The person opens the invite and makes a passkey.
    final person = await (await browser.createIncognitoBrowserContext())
        .newPage();
    await addAuthenticator(person);
    try {
      await person.goto(link, wait: Until.networkIdle);
    } on Object catch (error) {
      // The error of puppeteer holds the URL, and so the invite code
      // (GH48-AC12). Throw a message without it.
      throw StateError('The invite page did not load (${error.runtimeType}).');
    }
    await person.waitForSelector('[data-test="invite"]');
    await person.type('[data-test="invite-name"]', 'Dev Check Person');
    await click(person, '[data-action="accept-invite"]');
    await person.waitForSelector('[data-test="links"]');
    expect(await text(person, '[data-test="login"]'), 'Dev Check Person');
    expect(await passkeyCount(person), 1);
    await person.waitForSelector('[data-test="recovery-panel"]');
    await click(person, '[data-action="close-recovery-code"]');
    await person.waitForSelector('[data-test="recovery-panel"]', hidden: true);
    stdout.writeln(
      'GH48-AC10 the invite made a passkey and signed the person in',
    );

    // Sign out, then sign in with the passkey.
    await openWebSettings(person);
    await Future.wait([
      person.waitForNavigation(wait: Until.networkIdle),
      person.click('[data-action="sign-out"]'),
    ]);
    await person.waitForSelector('[data-test="sign-in"]');
    await click(person, '[data-action="sign-in-passkey"]');
    await person.waitForSelector('[data-test="links"]');
    expect(await text(person, '[data-test="login"]'), 'Dev Check Person');
    stdout.writeln(
      'GH48-AC10 the person signed out and signed in with the passkey',
    );
  });
}
