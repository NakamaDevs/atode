/// Chrome's virtual authenticator for the passkey E2E (GH53-AC33).
///
/// A virtual authenticator belongs to one page, so a passkey that one page
/// made is not in another page. [copyPasskeys] moves the credentials, as a
/// synced passkey moves between the windows of one person.
library;

import 'package:puppeteer/protocol/web_authn.dart';
import 'package:puppeteer/puppeteer.dart';

/// The authenticator of each page of the run.
final _authenticators = <Page, AuthenticatorId>{};

/// Gives [page] a platform authenticator that verifies the user and
/// answers at once, with no prompt on the screen.
Future<void> addAuthenticator(Page page) async {
  if (_authenticators[page] != null) return;
  final webAuthn = page.devTools.webAuthn;
  await webAuthn.enable();
  _authenticators[page] = await webAuthn.addVirtualAuthenticator(
    VirtualAuthenticatorOptions(
      protocol: AuthenticatorProtocol.ctap2,
      transport: AuthenticatorTransport.internal,
      hasResidentKey: true,
      hasUserVerification: true,
      isUserVerified: true,
      automaticPresenceSimulation: true,
    ),
  );
}

/// How many passkeys the authenticator of [page] holds.
Future<int> passkeyCount(Page page) async =>
    (await page.devTools.webAuthn.getCredentials(_authenticators[page]!))
        .length;

/// How many times the run copied the passkeys.
var _copies = 0;

/// Gives [to] an authenticator with the passkeys of [from].
///
/// Each copy has a higher signature counter than the copy before it. The
/// server refuses a counter that goes back, because that is the sign of a
/// cloned authenticator (WebAuthn section 7.2 step 22), and two pages with
/// the same passkey would look like a clone.
Future<void> copyPasskeys(Page from, Page to) async {
  await addAuthenticator(to);
  final credentials = await from.devTools.webAuthn.getCredentials(
    _authenticators[from]!,
  );
  _copies++;
  for (final credential in credentials) {
    final json = credential.toJson();
    json['signCount'] = credential.signCount + 1000 * _copies;
    await to.devTools.webAuthn.addCredential(
      _authenticators[to]!,
      Credential.fromJson(json),
    );
  }
}
