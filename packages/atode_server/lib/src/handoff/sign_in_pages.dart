import 'dart:convert';

/// The pages of the browser hand-off (GH-53): server-made HTML, one style
/// sheet, and one script. They do not need the web app's build.
///
/// The Content-Security-Policy allows no inline script and no inline
/// style, so both come from their own paths. The theme, `/atode.css`, and
/// its fonts come from the files of the web app (GH65-AC6). Without them
/// the pages use the system font and system colors, and the buttons keep
/// their borders, and Allow keeps its fill.

const _escape = HtmlEscape();

String _shell(String title, String body) =>
    '<!doctype html>\n'
    '<html lang="en"><head><meta charset="utf-8">'
    '<meta name="viewport" content="width=device-width, initial-scale=1">'
    '<meta name="robots" content="noindex">'
    '<title>${_escape.convert(title)}</title>'
    '<link rel="stylesheet" href="/atode.css">'
    '<link rel="stylesheet" href="/oauth/page.css">'
    '</head><body><main>$body</main>'
    '<script src="/oauth/page.js"></script></body></html>\n';

String _who(String client, String label, String target) =>
    '<dl>'
    '<dt>Client</dt><dd id="client">${_escape.convert(client)}</dd>'
    '<dt>Name</dt><dd id="label">${_escape.convert(label)}</dd>'
    '<dt>Returns to</dt><dd id="target">${_escape.convert(target)}</dd>'
    '</dl>'
    '<p class="note">Only continue if you started this sign-in on your own '
    'computer.</p>';

/// The way in for a person with no account (GH110-AC1): a closed section
/// with the invite and the name. After it, the script shows the recovery
/// code in `#sign-up-done`.
const _signUp =
    '<details id="sign-up"><summary>Have an invite? Make an account</summary>'
    '<form id="sign-up-form">'
    '<p class="note">Atode has no password. You make a passkey, which signs '
    'you in with your fingerprint, your face, or the password of this '
    'device.</p>'
    '<label for="invite">Invite link or code</label>'
    '<input id="invite" type="text" autocomplete="off" autocapitalize="none" '
    'spellcheck="false">'
    '<label for="name">Your name</label>'
    '<input id="name" type="text" maxlength="64" autocomplete="name">'
    '<p><button id="make-passkey" class="primary" type="submit">'
    'Make a passkey</button></p>'
    '</form></details>'
    '<section id="sign-up-done" hidden>'
    '<h2>Save your recovery code</h2>'
    '<p>Your account is ready. This code lets you in when you lose your '
    'passkey. Atode shows it one time. Keep it in a safe place.</p>'
    '<p><code id="recovery-code"></code></p>'
    '<p><a id="continue" class="button primary" href="/oauth/consent">'
    'I saved the code. Continue</a></p>'
    '</section>';

/// The page of `GET /oauth/authorize` (GH53-AC21): who asks, a passkey
/// first, GitHub second, an invite third, and Deny.
String signInPage({
  required String client,
  required String label,
  required String target,
}) => _shell(
  'Sign in to Atode',
  '<h1>Connect to Atode</h1>'
      '<p>This client asks to use your Atode account:</p>'
      '${_who(client, label, target)}'
      '<p><button id="passkey" class="primary" type="button">'
      'Allow with a passkey</button></p>'
      '<p><a id="github" class="button" href="/auth/github/start?for=handoff">'
      'Sign in with GitHub</a></p>'
      '$_signUp'
      '<p><button id="deny" type="button">Deny</button></p>'
      '<p id="status" role="status"></p>',
);

/// The page after a GitHub sign-in (GH53-AC23) or a sign-up with an invite
/// (GH110-AC3): Allow or Deny. [form] is the one-time value that Allow
/// sends back. [gitHub] tells which of the two it was.
String consentPage({
  required String client,
  required String label,
  required String target,
  required String account,
  required String form,
  bool gitHub = true,
}) => _shell(
  'Allow this client?',
  '<h1>Allow this client?</h1>'
      '<p>You are signed in ${gitHub ? 'with GitHub ' : ''}as '
      '<strong id="account">${_escape.convert(account)}</strong>. This '
      'client asks to use your Atode account:</p>'
      '${_who(client, label, target)}'
      '<p><button id="allow" class="primary" type="button" '
      'data-consent="${_escape.convert(form)}">Allow</button></p>'
      '<p><button id="deny" type="button">Deny</button></p>'
      '<p id="status" role="status"></p>',
);

/// What an MCP client asks for (GH51-AC12). Any person can make an MCP
/// client, so the page says that nobody checked the name, and shows where
/// the client comes from and where the sign-in goes.
String _mcpWho({
  required String name,
  required String source,
  required String target,
  required bool loopback,
}) =>
    '<dl>'
    '<dt>Client</dt><dd id="client">${_escape.convert(name)}</dd>'
    '<dt>From</dt><dd id="source">${_escape.convert(source)}</dd>'
    '<dt>Returns to</dt><dd id="target">${_escape.convert(target)}</dd>'
    '<dt>Gets</dt><dd id="access">Read, save, and change the links of '
    'this account.</dd>'
    '</dl>'
    '<p class="note" id="unchecked">This name comes from the client. Atode '
    'did not check it.</p>'
    '${loopback ? '<p class="note" id="loopback">Any program on this '
              'computer can receive this sign-in.</p>' : ''}'
    '<p class="note">Only continue if you started this sign-in.</p>';

/// The page of `GET /oauth/authorize` for an MCP client (GH51-AC12): who
/// asks, a passkey first, GitHub second, and Deny. A sign-in is not the
/// consent: the consent page comes after it.
String mcpSignInPage({
  required String name,
  required String source,
  required String target,
  required bool loopback,
}) => _shell(
  'Sign in to Atode',
  '<h1>Connect to Atode</h1>'
      '<p>This MCP client asks to use your Atode account:</p>'
      '${_mcpWho(name: name, source: source, target: target, loopback: loopback)}'
      '<p><button id="passkey" class="primary" type="button">'
      'Sign in with a passkey</button></p>'
      '<p><a id="github" class="button" href="/auth/github/start?for=handoff">'
      'Sign in with GitHub</a></p>'
      '$_signUp'
      '<p><button id="deny" type="button">Deny</button></p>'
      '<p id="status" role="status"></p>',
);

/// The consent page of an MCP client (GH51-AC12): Allow or Deny. [form] is
/// the one-time value that Allow sends back.
String mcpConsentPage({
  required String name,
  required String source,
  required String target,
  required bool loopback,
  required String account,
  required String form,
}) => _shell(
  'Allow this client?',
  '<h1>Allow this client?</h1>'
      '<p>You are signed in as '
      '<strong id="account">${_escape.convert(account)}</strong>. This '
      'MCP client asks to use your Atode account:</p>'
      '${_mcpWho(name: name, source: source, target: target, loopback: loopback)}'
      '<p><button id="allow" class="primary" type="button" '
      'data-consent="${_escape.convert(form)}">Allow</button></p>'
      '<p><button id="deny" type="button">Deny</button></p>'
      '<p id="status" role="status"></p>',
);

/// A page for a sign-in that cannot go on.
String errorPage(String title, String text) => _shell(
  title,
  '<h1>${_escape.convert(title)}</h1><p id="error">${_escape.convert(text)}</p>',
);

/// The style sheet of the pages, at `/oauth/page.css`.
const signInStyle = '''
:root { color-scheme: light dark; }
body { margin: 0; padding: 2.5rem 1rem; }
main {
  max-width: 28rem; margin: 0 auto; padding: 1.5rem;
  border: 1px solid var(--card-border); border-radius: var(--radius-4xl);
  background: var(--card); color: var(--card-foreground);
  box-shadow: var(--shadow-md);
}
h1 { margin: 0 0 0.75rem; }
dl {
  display: grid; grid-template-columns: max-content 1fr; gap: 0.25rem 1rem;
  padding: 0.75rem 1rem; border-radius: var(--radius-2xl);
  background: var(--muted);
}
dt { font-weight: 600; }
dd { margin: 0; overflow-wrap: anywhere; }
.note { font-size: 0.875rem; }
button, .button {
  display: flex; align-items: center; justify-content: center;
  width: 100%; margin: 0.5rem 0; min-height: 2.5rem; padding: 0 1rem;
  border: 1px solid var(--border, currentColor);
  border-radius: var(--radius-4xl, 0.5rem); color: inherit;
  font: inherit; text-decoration: none; cursor: pointer;
}
button.primary, .button.primary {
  border-color: transparent;
  background: var(--primary, CanvasText); color: var(--primary-foreground, Canvas);
}
button:disabled { opacity: 0.5; cursor: default; }
details { margin: 0.5rem 0; }
summary { cursor: pointer; padding: 0.5rem 0; }
label { display: block; margin: 0.75rem 0 0.25rem; }
input { box-sizing: border-box; width: 100%; }
#recovery-code { font-size: 1.125rem; user-select: all; }
[hidden] { display: none; }
#status { min-height: 1.5rem; }
''';

/// The script of the pages, at `/oauth/page.js`. It runs the passkey
/// prompt, and sends Allow and Deny. The answers hold the redirect to the
/// client, and the script goes there.
const signInScript = r'''
(() => {
  'use strict';
  const byId = (id) => document.getElementById(id);
  const status = byId('status');
  const say = (text) => { if (status) status.textContent = text; };
  const b64 = (buffer) => btoa(String.fromCharCode(...new Uint8Array(buffer)))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  const raw = (text) => Uint8Array.from(
    atob(text.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
  const post = async (path, body) => {
    const response = await fetch(path, {
      method: 'POST',
      headers: {'content-type': 'application/json'},
      body: JSON.stringify(body),
    });
    let json = {};
    try { json = await response.json(); } catch (_) { /* not JSON */ }
    return {status: response.status, body: json};
  };
  const buttons = () => document.querySelectorAll('button');
  const busy = (on) => buttons().forEach((b) => { b.disabled = on; });
  const leave = (answer) => {
    if (answer.status === 200 && answer.body.redirect) {
      say('Done. You can close this window.');
      location.assign(answer.body.redirect);
      return true;
    }
    if (answer.status === 429) {
      say('Too many tries. Wait a minute, then try again.');
    } else if (answer.body.error === 'no_request') {
      say('This sign-in has ended. Start it again from the client.');
    }
    return false;
  };

  const passkey = byId('passkey');
  if (passkey) {
    if (!window.PublicKeyCredential) {
      passkey.disabled = true;
      say('This browser has no passkeys. Use GitHub.');
    }
    passkey.addEventListener('click', async () => {
      busy(true);
      say('');
      try {
        const options = await post('/auth/passkey/options',
          {purpose: 'sign-in', handoff: true});
        if (options.status !== 200) {
          if (!leave(options)) say(status.textContent || 'The sign-in did not start. Try again.');
          busy(false);
          return;
        }
        const credential = await navigator.credentials.get({publicKey: {
          challenge: raw(options.body.challenge),
          rpId: options.body.rpId,
          userVerification: 'required',
          timeout: options.body.timeout,
        }});
        const response = credential.response;
        const answer = await post('/auth/passkey/sign-in', {
          id: credential.id,
          clientDataJSON: b64(response.clientDataJSON),
          authenticatorData: b64(response.authenticatorData),
          signature: b64(response.signature),
          userHandle: response.userHandle ? b64(response.userHandle) : '',
        });
        if (leave(answer)) return;
        if (!status.textContent) say('This passkey did not work.');
      } catch (_) {
        say('The sign-in did not finish. Try again.');
      }
      busy(false);
    });
  }

  // The sign-up with an invite (GH-110). The page stays open after it: the
  // recovery code shows one time.
  const signUp = byId('sign-up-form');
  if (signUp) {
    if (!window.PublicKeyCredential) byId('make-passkey').disabled = true;
    // The code of an invite link is in its fragment. Null is for a link of
    // another server: its code must not go to this one.
    const codeOf = (text) => {
      if (!/^https?:/i.test(text)) return text;
      try {
        const link = new URL(text);
        return link.origin === location.origin ? link.hash.slice(1) : null;
      } catch (_) {
        return '';
      }
    };
    const problem = (answer) => {
      if (leave(answer) || status.textContent) return;
      say({
        invite_invalid: 'This invite does not work.',
        bad_name: 'Enter a name of 1 to 64 characters.',
        too_many_passkeys: 'This account has the most passkeys it can have.',
      }[answer.body.error] || 'The passkey was not saved. Try again.');
    };
    signUp.addEventListener('submit', async (event) => {
      event.preventDefault();
      say('');
      const invite = codeOf(byId('invite').value.trim());
      const name = byId('name').value.trim();
      if (invite === null) {
        say('This invite is for another server.');
        return;
      }
      if (!invite) { say('Enter your invite link or code.'); return; }
      if (!name) { say('Enter your name. It shows in the app.'); return; }
      busy(true);
      try {
        const options = await post('/auth/passkey/options',
          {purpose: 'register', invite, displayName: name, handoff: true});
        if (options.status !== 200) {
          problem(options);
          busy(false);
          return;
        }
        const asked = options.body;
        const credential = await navigator.credentials.create({publicKey: {
          ...asked,
          challenge: raw(asked.challenge),
          user: {...asked.user, id: raw(asked.user.id)},
          excludeCredentials: asked.excludeCredentials.map(
            (c) => ({...c, id: raw(c.id)})),
        }});
        const answer = await post('/auth/passkey/register', {
          clientDataJSON: b64(credential.response.clientDataJSON),
          attestationObject: b64(credential.response.attestationObject),
          handoff: true,
        });
        if (answer.status !== 200) {
          problem(answer);
          busy(false);
          return;
        }
        const next = answer.body.next;
        // A recovery invite of an account gives no new code.
        if (next && !answer.body.recoveryCode) {
          location.assign(next);
          return;
        }
        // Only the code and "Continue" stay on the page.
        for (const part of document.querySelectorAll('main > :not(section)')) {
          if (part !== status) part.hidden = true;
        }
        byId('recovery-code').textContent = answer.body.recoveryCode || '';
        byId('continue').hidden = !next;
        byId('sign-up-done').hidden = false;
        if (!next) {
          say('The account is ready, but this sign-in has ended. Save the '
            + 'code, then start the sign-in again from the client.');
        }
        return;
      } catch (_) {
        say('The passkey was not made. Try again.');
      }
      busy(false);
    });
  }

  const decide = async (body) => {
    busy(true);
    say('');
    try {
      const answer = await post('/oauth/consent', body);
      if (leave(answer)) return;
      if (!status.textContent) say('This did not work. Start the sign-in again.');
    } catch (_) {
      say('This did not work. Try again.');
    }
    busy(false);
  };
  const allow = byId('allow');
  if (allow) {
    allow.addEventListener('click',
      () => decide({allow: true, consent: allow.dataset.consent}));
  }
  const deny = byId('deny');
  if (deny) deny.addEventListener('click', () => decide({allow: false}));
})();
''';
