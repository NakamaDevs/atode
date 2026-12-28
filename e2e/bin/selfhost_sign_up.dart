/// Opens an invite of a self-hosted server in Chrome, makes a passkey with
/// Chrome's virtual authenticator, makes a token on the Settings page, and
/// saves and lists a link with it (GH113-AC3, AC4, AC6).
///
/// `scripts/selfhost_e2e.py` runs it. The invite comes in `ATODE_INVITE`,
/// and the token goes to the file `ATODE_TOKEN_FILE`, so no output has them.
/// `ATODE_SIGN_IN_EXTENSIONS` is a JSON object of extension IDs by the name of
/// their build. The program completes the sign-in of each one (GH168-AC1,
/// AC2). `ATODE_HOST_RULES` is Chrome's `--host-resolver-rules`, for the HTTPS
/// flow with a name that is not in DNS.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:crypto/crypto.dart';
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

    await openWebSettings(page);
    await page.waitForSelector('[data-test="client-label"]', visible: true);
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
    await openSavedLinks(page);
    _check(
      'the web app lists the link',
      (await text('[data-test="link"]')).contains('Self-hosted link'),
    );

    final extensions = jsonDecode(
      environment['ATODE_SIGN_IN_EXTENSIONS'] ?? '{}',
    ) as Map<String, dynamic>;
    for (final MapEntry(key: build, value: id) in extensions.entries) {
      await _signIn(page, invite.resolve('/'), build, '$id');
    }
  } finally {
    await browser.close();
  }
}

/// Completes the sign-in of the extension [id], as `chrome.identity` does:
/// the sign-in page, "Allow with a passkey", the redirect to the address of
/// the extension, and the exchange of the code for a token. Chrome gives the
/// Store ID only to the item from the Store, so no extension is loaded.
Future<void> _signIn(Page page, Uri server, String build, String id) async {
  final random = Random.secure();
  String secret() => base64Url
      .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
      .replaceAll('=', '');
  final verifier = secret();
  final state = secret();
  final redirect = 'https://$id.chromiumapp.org/oauth';
  const client = 'atode-chrome-extension';

  // Chrome catches this address for a real extension. Here it goes nowhere.
  await page.setRequestInterception(true);
  final answered = page.onRequest
      .where((request) => request.url.startsWith('$redirect?'))
      .first
      .timeout(const Duration(seconds: 60));
  final requests = page.onRequest.listen(
    (request) => request.url.startsWith(redirect)
        ? request.abort()
        : request.continueRequest(),
  );
  await page.goto(
    '${server.resolve('/oauth/authorize').replace(queryParameters: {'response_type': 'code', 'client_id': client, 'redirect_uri': redirect, 'state': state, 'code_challenge': base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', ''), 'code_challenge_method': 'S256', 'label': 'E2E $build'})}',
    wait: Until.networkIdle,
  );
  await page.waitForSelector('#passkey', visible: true);
  await page.click('#passkey');
  final answer = Uri.parse((await answered).url).queryParameters;
  await requests.cancel();
  await page.setRequestInterception(false);

  final http = HttpClient();
  try {
    Future<(int, Map<String, dynamic>)> post(
      String path,
      ContentType type,
      String body, {
      String? token,
    }) async {
      final request = await http.postUrl(server.resolve(path));
      request.headers.contentType = type;
      if (token != null) request.headers.set('Authorization', 'Bearer $token');
      request.write(body);
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      final json = text.isEmpty ? null : jsonDecode(text);
      return (
        response.statusCode,
        json is Map<String, dynamic> ? json : <String, dynamic>{},
      );
    }

    final (_, tokens) = await post(
      '/oauth/token',
      ContentType('application', 'x-www-form-urlencoded'),
      Uri(
        queryParameters: {
          'grant_type': 'authorization_code',
          'code': answer['code'] ?? '',
          'code_verifier': verifier,
          'redirect_uri': redirect,
          'client_id': client,
        },
      ).query,
    );
    final token = tokens['access_token'];
    final (status, _) = await post(
      '/link',
      ContentType.json,
      jsonEncode({
        'method': 'list',
        'cursor': null,
        'limit': 10,
        'build': 'e2e/1.0.0',
      }),
      token: '$token',
    );
    _check(
      'GH168 the sign-in completes for the ID of the $build build, and its '
      'token lists the links',
      answer['state'] == state && token is String && status == 200,
    );
  } finally {
    http.close();
  }
}

void _check(String what, bool ok) {
  stdout.writeln('${ok ? 'PASS' : 'FAIL'} $what');
  if (!ok) throw StateError(what);
}
