/// Opens an invite of a self-hosted server in Chrome, makes a passkey with
/// Chrome's virtual authenticator, makes a token on the account page, and
/// saves and lists a link with it (GH113-AC3, AC4, AC6).
///
/// `scripts/selfhost_e2e.py` runs it. The invite comes in `ATODE_INVITE`,
/// and the token goes to the file `ATODE_TOKEN_FILE`, so no output has them.
/// `ATODE_HOST_RULES` is Chrome's `--host-resolver-rules`, for the HTTPS
/// flow with a name that is not in DNS.
library;

import 'dart:io';

import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:puppeteer/puppeteer.dart';

const _person = 'Self-host E2E';
const _link = 'https://example.com/gh113';

Future<void> main() async {
  final environment = Platform.environment;
  final invite = Uri.parse(environment['ATODE_INVITE']!);
  final rules = environment['ATODE_HOST_RULES'];
  final browser = await puppeteer.launch(
    executablePath: ExtensionHarness.chromePath(),
    headless: true,
    args: [
      if (rules != null) ...[
        '--host-resolver-rules=$rules',
        // The test proxy signs its own certificate.
        '--ignore-certificate-errors',
      ],
    ],
  );
  try {
    final page = await browser.newPage();
    await addAuthenticator(page);
    Future<String> text(String selector) async {
      final element = await page.waitForSelector(selector, visible: true);
      final value = await element!.evaluate<String?>('e => e.textContent');
      return (value ?? '').trim();
    }

    Future<void> click(String selector) async {
      await page.waitForSelector(selector, visible: true);
      await page.click(selector);
    }

    await page.goto('$invite', wait: Until.networkIdle);
    await page.waitForSelector('[data-test="invite-name"]', visible: true);
    await page.type('[data-test="invite-name"]', _person);
    await click('[data-action="accept-invite"]');
    _check(
      'the page shows a recovery code',
      RegExp(r'^[A-Z0-9]{5}(-[A-Z0-9]{5}){3}$')
          .hasMatch(await text('[data-test="recovery-code"]')),
    );
    await click('[data-action="close-recovery-code"]');
    _check(
      'the new person is signed in with a passkey',
      await text('[data-test="login"]') == _person &&
          await passkeyCount(page) == 1,
    );

    await page.type('[data-test="client-label"]', 'E2E client');
    await click('[data-action="add-client"]');
    final token = await text('[data-test="token"]');
    File(environment['ATODE_TOKEN_FILE']!).writeAsStringSync(token);
    await click('[data-action="close-token"]');

    // The calls that a client makes, on the public address of the server.
    final answer = await page.evaluate<Map<dynamic, dynamic>>(
      '''async (token, url, now) => {
        const call = async (body) => {
          const answer = await fetch('/link', {
            method: 'POST',
            credentials: 'omit',
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ' + token,
            },
            body: JSON.stringify(body),
          });
          return {status: answer.status, body: await answer.json()};
        };
        const saved = await call({method: 'save', links: [{
          url, normalizedUrl: url, title: 'Self-hosted link', savedAt: now,
          tags: [], favorite: false, source: 'manual'}]});
        const listed = await call(
          {method: 'list', cursor: null, limit: 10, build: 'e2e/1.0.0'});
        return {saved: saved.status, listed: listed.status,
          urls: (listed.body.links || []).map((link) => link.url)};
      }''',
      args: [token, _link, DateTime.now().toUtc().toIso8601String()],
    );
    _check('a client saves a link with the token', answer['saved'] == 200);
    _check(
      'a client lists the link',
      answer['listed'] == 200 && '${answer['urls']}' == '[$_link]',
    );
    await page.reload(wait: Until.networkIdle);
    _check(
      'the web app lists the link',
      (await text('[data-test="link"]')).contains('Self-hosted link'),
    );
  } finally {
    await browser.close();
  }
}

void _check(String what, bool ok) {
  stdout.writeln('${ok ? 'PASS' : 'FAIL'} $what');
  if (!ok) throw StateError(what);
}
