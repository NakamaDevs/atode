import 'dart:js_interop';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import 'package:atode_core/atode_core.dart' show LinkSource;

import 'account_data_controller.dart' show deleteAccountPath;
import 'app_controller.dart';
import 'browser_navigation.dart';
import 'navigation_icons.dart';
import 'navigation_link.dart';
import 'search.dart';
import 'sessions_controller.dart';
import 'sessions_view.dart';

part 'navigation_view.dart';
part 'link_view.dart';

/// What the demo adds to the views (GH-147). The real app has none of it:
/// the real web app does not change links (GH-99).
typedef DemoParts = ({
  Component banner,
  Component saveForm,
  Component Function(LinkRow row, int index) rowActions,
});

/// The web app, rendered from [AppController]. It holds no logic of its
/// own: every action goes to the controller.
class AppView extends StatefulComponent {
  const AppView(
    this.controller,
    this.navigation, {
    this.signin,
    this.github,
    this.path = '/',
    this.fragment = '',
    this.search = '',
    this.demo,
    super.key,
  });

  /// The `github` query parameter of the page address.
  final String? github;

  /// The path and the fragment of the page address.
  final String path;
  final String fragment;

  final AppController controller;
  final BrowserNavigation navigation;

  /// The `signin` query parameter of the page address.
  final String? signin;

  /// The query part of the page address, with its search (GH99-AC10).
  final String search;

  /// Null in the real app (GH-147).
  final DemoParts? demo;

  @override
  State<AppView> createState() => _AppViewState();
}

class _AppViewState extends State<AppView> {
  String _label = '';
  String _name = '';
  String _code = '';
  String _passkeyLabel = '';
  String _email = '';
  String _recoveryEmail = '';

  /// The search form as the person edits it, or null before an edit: then
  /// the form shows the search of the controller (GH-99).
  WebSearch? _draft;
  WebSearch get _form => _draft ?? _c.search;
  void _edit(WebSearch Function(WebSearch form) change) =>
      _draft = change(_form);

  AppController get _c => component.controller;
  BrowserNavigation get _nav => component.navigation;
  bool _menuOpen = false;
  String _tokenOrigin = '#client-label';
  String _archiveOrigin = '[data-action="delete-selected"]';
  bool _tokenVisible = false;
  bool _codeVisible = false;
  (LinkRow, int)? _preview;
  void _update(void Function() edit) => setState(edit);

  @override
  void initState() {
    super.initState();
    _nav
      ..resized = _resize
      ..beforeMove = _leave;
    _c.onChange = () {
      if (_c.phase == Phase.signedOut) _leave();
      setState(() {});
      component.navigation.rendered();
      if (_c.busy) return;
      if (_c.shownToken != null && !_tokenVisible) {
        focusAfterPaint('[data-test="token-panel"] h2');
      }
      if (_c.shownRecoveryCode != null && !_codeVisible) {
        focusAfterPaint('[data-test="recovery-panel"] h2');
      }
      _tokenVisible = _c.shownToken != null;
      _codeVisible = _c.shownRecoveryCode != null;
    };
    _c.viewport?.listen(_c.moved);
    _c.start(
      signin: component.signin,
      github: component.github,
      path: component.path,
      fragment: component.fragment,
      search: component.search,
    );
  }

  @override
  Component build(BuildContext context) {
    if (_c.phase == Phase.signedIn) return _shell();
    return div(classes: 'app', [
      header([
        h1([Component.text('Atode')]),
      ]),
      if (_c.notice != null) _notice(),
      if (_c.shownRecoveryCode != null) _recoveryPanel(),
      ...switch (_c.phase) {
        Phase.loading => [
          p([Component.text('Loading…')]),
        ],
        Phase.signedOut => [_signIn()],
        Phase.invite => [_invite()],
        Phase.recover => [_recover(), if (_c.emailOffered) _recoverByEmail()],
        Phase.recoverEmail => [_recoverEmail()],
        Phase.signedIn => const <Component>[],
      },
    ]);
  }

  Component _notice() => p(
    classes: 'notice',
    attributes: {'data-test': 'notice', 'role': 'status'},
    [Component.text(_c.notice!)],
  );

  Component _signIn() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'sign-in'},
    [
      p([Component.text('Sign in to see your saved links and your devices.')]),
      // A passkey is the first action, and GitHub the second (GH53-AC14).
      if (_c.passkeysOffered)
        button(
          type: ButtonType.button,
          classes: 'button primary',
          disabled: _c.busy || !_c.passkeysSupported,
          attributes: {'data-action': 'sign-in-passkey'},
          onClick: _c.signInWithPasskey,
          [Component.text('Sign in with a passkey')],
        ),
      a(
        href: '/auth/github/start',
        classes: _c.passkeysOffered ? 'button' : 'button primary',
        attributes: {'data-action': 'sign-in'},
        [Component.text('Sign in with GitHub')],
      ),
      if (_c.passkeysOffered) ...[
        if (!_c.passkeysSupported)
          p(
            attributes: {'data-test': 'no-passkeys'},
            [Component.text('This browser does not have passkeys.')],
          ),
        p(classes: 'help', [
          a(
            href: '/recover',
            attributes: {'data-action': 'recover'},
            [
              Component.text(
                _c.emailOffered
                    ? 'Lost your passkey? Use your recovery code or your '
                          'email.'
                    : 'Lost your passkey? Use your recovery code.',
              ),
            ],
          ),
        ]),
      ],
    ],
  );

  Component _invite() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'invite'},
    [
      h2([Component.text('You are invited to Atode')]),
      p([
        Component.text(
          'Enter your name, then make a passkey. A passkey signs you in '
          'with your fingerprint, your face, or the password of this '
          'device. Atode has no password.',
        ),
      ]),
      form(
        classes: 'add-client',
        events: {
          'submit': (event) {
            event.preventDefault();
            _c.acceptInvite(_name);
          },
        },
        [
          label(htmlFor: 'invite-name', [Component.text('Your name')]),
          input<String>(
            id: 'invite-name',
            type: InputType.text,
            attributes: {
              'maxlength': '64',
              'autocomplete': 'name',
              'data-test': 'invite-name',
            },
            onInput: (value) => _name = value,
          ),
          button(
            type: ButtonType.submit,
            classes: 'button primary',
            disabled: _c.busy || !_c.passkeysSupported,
            attributes: {'data-action': 'accept-invite'},
            [Component.text('Make a passkey')],
          ),
        ],
      ),
      if (!_c.passkeysSupported)
        p(
          attributes: {'data-test': 'no-passkeys'},
          [Component.text('This browser does not have passkeys.')],
        ),
    ],
  );

  Component _recover() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'recover'},
    [
      h2([Component.text('Use your recovery code')]),
      p([
        Component.text(
          'Enter the recovery code that you saved, then make a new '
          'passkey. The code works one time. You get a new code after it.',
        ),
      ]),
      form(
        classes: 'add-client',
        events: {
          'submit': (event) {
            event.preventDefault();
            _c.recover(_code);
          },
        },
        [
          label(htmlFor: 'recovery-code', [Component.text('Recovery code')]),
          input<String>(
            id: 'recovery-code',
            type: InputType.text,
            attributes: {
              'maxlength': '40',
              'autocomplete': 'off',
              'spellcheck': 'false',
              'placeholder': 'XXXXX-XXXXX-XXXXX-XXXXX',
              'data-test': 'recovery-code-input',
            },
            onInput: (value) => _code = value,
          ),
          button(
            type: ButtonType.submit,
            classes: 'button primary',
            disabled: _c.busy || !_c.passkeysSupported,
            attributes: {'data-action': 'use-recovery-code'},
            [Component.text('Make a new passkey')],
          ),
        ],
      ),
      if (!_c.emailOffered)
        p(classes: 'help', [
          a(href: '/', [Component.text('Back to sign-in')]),
        ]),
    ],
  );

  /// The form that asks for a recovery link (GH55-AC18).
  Component _recoverByEmail() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'recover-by-email'},
    [
      h2([Component.text('Or get a link by email')]),
      if (_c.recoverySent)
        p(
          attributes: {'data-test': 'recovery-sent', 'role': 'status'},
          [
            Component.text(
              'If an account has this address, we sent a link to it. The '
              'link works for 20 minutes.',
            ),
          ],
        )
      else ...[
        p([
          Component.text(
            'Enter the recovery email of your account. We send a link that '
            'lets you make a new passkey.',
          ),
        ]),
        form(
          classes: 'add-client',
          events: {
            'submit': (event) {
              event.preventDefault();
              _c.sendRecoveryLink(_recoveryEmail);
            },
          },
          [
            label(htmlFor: 'recovery-email', [Component.text('Email')]),
            input<String>(
              id: 'recovery-email',
              type: InputType.email,
              attributes: {
                'maxlength': '254',
                'autocomplete': 'email',
                'data-test': 'recovery-email-input',
              },
              onInput: (value) => _recoveryEmail = value,
            ),
            button(
              type: ButtonType.submit,
              classes: 'button',
              disabled: _c.busy,
              attributes: {'data-action': 'send-recovery-link'},
              [Component.text('Send link')],
            ),
          ],
        ),
      ],
      p(classes: 'help', [
        a(href: '/', [Component.text('Back to sign-in')]),
      ]),
    ],
  );

  /// The page of a recovery link from an email (GH55-AC19).
  Component _recoverEmail() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'recover-email'},
    [
      h2([Component.text('Get back into your account')]),
      p([
        Component.text(
          'Make a new passkey for your account. The link that you opened '
          'works one time.',
        ),
      ]),
      button(
        type: ButtonType.button,
        classes: 'button primary',
        disabled: _c.busy || !_c.passkeysSupported,
        attributes: {'data-action': 'recover-by-email'},
        onClick: _c.recoverByEmail,
        [Component.text('Make a new passkey')],
      ),
      if (!_c.passkeysSupported)
        p(
          attributes: {'data-test': 'no-passkeys'},
          [Component.text('This browser does not have passkeys.')],
        ),
      p(classes: 'help', [
        a(href: '/recover', [Component.text('Ask for a new link')]),
      ]),
    ],
  );

  /// The recovery email on the account page (GH55-AC17).
  Component _emailSection() => section(
    classes: 'clients',
    attributes: {'data-test': 'email'},
    [
      sectionTitle('Recovery email', 'mail'),
      if (!_c.emailAvailable)
        p(
          attributes: {'data-test': 'email-off'},
          [Component.text('This server sends no email.')],
        )
      else ...[
        p(
          attributes: {'data-test': 'email-address'},
          [Component.text(_c.email ?? 'No address.')],
        ),
        if (_c.pendingEmail != null)
          p(
            attributes: {'data-test': 'email-pending'},
            [
              Component.text(
                '${_c.pendingEmail} waits. Open the link in the message '
                'that we sent to it.',
              ),
            ],
          ),
        form(
          classes: 'add-client',
          events: {
            'submit': (event) {
              event.preventDefault();
              _c.saveEmail(_email);
            },
          },
          [
            label(htmlFor: 'email-input', [
              Component.text(_c.email == null ? 'Address' : 'New address'),
            ]),
            input<String>(
              id: 'email-input',
              type: InputType.email,
              attributes: {
                'maxlength': '254',
                'autocomplete': 'email',
                'data-test': 'email-input',
              },
              onInput: (value) => _email = value,
            ),
            button(
              type: ButtonType.submit,
              disabled: _c.busy,
              attributes: {'data-action': 'save-email'},
              [Component.text('Save')],
            ),
            if (_c.email != null || _c.pendingEmail != null)
              _button('remove-email', 'Remove', _c.removeEmail),
          ],
        ),
        p(classes: 'help', [
          Component.text(
            'If you lose every passkey, Atode sends a link to this address. '
            'The link lets you make a new passkey.',
          ),
        ]),
      ],
    ],
  );

  Component _recoveryPanel() => section(
    classes: 'token-panel',
    attributes: {'data-test': 'recovery-panel', 'role': 'alert'},
    [
      h2(
        attributes: {'tabindex': '-1'},
        [Component.text('Your recovery code')],
      ),
      p(classes: 'warning', [
        Component.text('You will not see this code again.'),
        Component.text(
          ' Save it in a safe place. It lets you make a new passkey if '
          'you lose this device.',
        ),
      ]),
      code(
        attributes: {'data-test': 'recovery-code'},
        [Component.text(_c.shownRecoveryCode!)],
      ),
      div(classes: 'actions', [
        _button(
          'copy-recovery-code',
          _c.recoveryCopied ? 'Copied' : 'Copy',
          _c.copyRecoveryCode,
        ),
        _button('close-recovery-code', 'I saved it', () {
          _c.closeRecoveryCode();
          focusAfterPaint('#heading');
        }),
      ]),
    ],
  );

  Component _passkeys() => section(
    classes: 'clients',
    attributes: {'data-test': 'passkeys'},
    [
      sectionTitle('Sign-in', 'key'),
      if (_c.passkeys.isEmpty)
        p(
          attributes: {'data-test': 'no-passkeys-yet'},
          [Component.text('No passkeys yet. You sign in with GitHub.')],
        )
      else
        ul([for (final (i, row) in _c.passkeys.indexed) _passkey(row, i)]),
      div(classes: 'actions sign-in-actions', [
        _button('add-passkey', 'Add a passkey', _c.addPasskey),
        if (_c.passkeys.isNotEmpty)
          _button(
            'new-recovery-code',
            'Make a new recovery code',
            _c.newRecoveryCode,
          ),
        if (!_c.hasGitHub)
          a(
            href: '/auth/github/start?for=link',
            classes: 'button',
            attributes: {'data-action': 'link-github'},
            [Component.text('Add GitHub sign-in')],
          ),
      ]),
      if (_c.passkeys.isNotEmpty)
        p(classes: 'help', [
          Component.text('A new recovery code ends the old one.'),
        ]),
    ],
  );

  Component _passkey(PasskeyRow row, int index) {
    final id = 'passkey-$index';
    final renaming = _c.renaming == row.id;
    final deleting = _c.deleting == row.id;
    void cancel() {
      _c.cancelPasskey();
      final action = renaming ? 'rename-passkey' : 'delete-passkey';
      focusAfterPaint('#$id [data-action="$action"]');
    }

    return li(
      id: id,
      classes: 'client',
      attributes: {'data-test': 'passkey', 'data-label': row.label},
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.label)]),
          span(classes: 'dates', [
            Component.text(
              'Added ${row.created} · last used ${row.lastUsed} · '
              '${row.where}',
            ),
          ]),
        ]),
        div(classes: 'actions', [
          if (renaming) ...[
            input<String>(
              type: InputType.text,
              value: row.label,
              attributes: {
                'maxlength': '100',
                'aria-label': 'Name of the passkey',
                'data-test': 'passkey-label',
              },
              onInput: (value) => _passkeyLabel = value,
            ),
            _button(
              'save-passkey',
              'Save',
              () => _c.renamePasskey(_passkeyLabel),
            ),
            _button('cancel-passkey', 'Cancel', cancel),
          ] else if (deleting) ...[
            span(
              attributes: {'role': 'alert'},
              [Component.text('This passkey stops working at once.')],
            ),
            _button('confirm-delete-passkey', 'Delete now', () {
              _c.confirmDeletePasskey();
            }),
            _button('cancel-passkey', 'Cancel', cancel),
          ] else ...[
            _button('rename-passkey', 'Rename', () {
              _passkeyLabel = row.label;
              _c.startRename(row.id);
              focusAfterPaint('[data-test="passkey-label"]');
            }),
            _button('delete-passkey', 'Delete', () {
              _c.askDeletePasskey(row.id);
              focusAfterPaint('[data-action="cancel-passkey"]');
            }),
          ],
        ]),
      ],
    );
  }

  Component _tokenPanel() => section(
    classes: 'token-panel',
    attributes: {'data-test': 'token-panel', 'role': 'alert'},
    [
      h2(
        attributes: {'tabindex': '-1'},
        [Component.text('Token for ${_c.shownTokenLabel}')],
      ),
      p(classes: 'warning', [
        Component.text('You will not see this token again.'),
        Component.text(' Copy it into the client now.'),
      ]),
      code(
        attributes: {'data-test': 'token'},
        [Component.text(_c.shownToken!)],
      ),
      div(classes: 'actions', [
        _button('copy', _c.copied ? 'Copied' : 'Copy', _c.copyToken),
        _button('close-token', 'Done', () {
          _c.closeToken();
          focusAfterPaint(_tokenOrigin);
        }),
      ]),
    ],
  );

  Component _clients() => section(
    classes: 'clients',
    attributes: {'data-test': 'clients'},
    [
      sectionTitle('Devices', 'devices'),
      if (_c.clients.isEmpty)
        p([Component.text('No devices yet.')])
      else
        ul([for (final (i, row) in _c.clients.indexed) _client(row, i)]),
      form(
        classes: 'add-client',
        events: {
          'submit': (event) {
            event.preventDefault();
            _tokenOrigin = '#client-label';
            _c.addClient(_label);
          },
        },
        [
          label(htmlFor: 'client-label', [Component.text('New device')]),
          input<String>(
            id: 'client-label',
            type: InputType.text,
            attributes: {
              'maxlength': '60',
              'placeholder': 'Work laptop',
              'autocomplete': 'off',
              'data-test': 'client-label',
            },
            onInput: (value) => _label = value,
          ),
          button(
            type: ButtonType.submit,
            disabled: _c.busy,
            attributes: {'data-action': 'add-client'},
            [Component.text('Add device')],
          ),
        ],
      ),
    ],
  );

  /// The last backup of each device (GH71-AC14). The devices write the
  /// backups to iCloud Drive or Google Drive and report the result here.
  Component _backups() {
    final backups = _c.backups;
    return section(
      classes: 'clients',
      attributes: {'data-test': 'backups'},
      [
        sectionTitle('Backups', 'backup'),
        if (backups == null)
          p([Component.text('The server did not give the backup reports.')])
        else if (backups.isEmpty)
          p([Component.text('No device reported a backup yet.')])
        else
          ul([
            for (final row in backups)
              li(
                classes: row.ok ? 'client' : 'client failed',
                attributes: {'data-test': 'backup', 'data-label': row.label},
                [
                  div(classes: 'text', [
                    span(classes: 'label', [Component.text(row.label)]),
                    span(classes: 'dates', [Component.text(row.at)]),
                  ]),
                  span(classes: 'result', [Component.text(row.result)]),
                ],
              ),
          ]),
      ],
    );
  }

  Component _client(ClientRow row, int index) {
    final id = 'device-$index';
    void ask(ClientAction action) {
      _c.ask(row.id, action);
      focusAfterPaint('[data-action="cancel"]');
    }

    final confirming = _c.confirming;
    final asking = confirming != null && confirming.id == row.id;
    return li(
      id: id,
      classes: row.revoked ? 'client revoked' : 'client',
      attributes: {'data-test': 'client', 'data-label': row.label},
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.label)]),
          span(classes: 'dates', [
            Component.text(
              'Added ${row.created} · last used ${row.lastUsed}'
              // A pasted token is the case of before #53: no more text.
              '${row.canRotate ? '' : ' · signed in with ${row.signIn}'}',
            ),
          ]),
          // The separator keeps "revoked" apart from the dates (#47).
          if (row.revoked) ...[
            Component.text(' · '),
            span(classes: 'state', [Component.text('revoked')]),
          ],
        ]),
        if (!row.revoked)
          div(classes: 'actions', [
            if (asking) ...[
              span(
                attributes: {'role': 'alert'},
                [
                  Component.text(
                    confirming.action == ClientAction.rotate
                        ? 'The old token stops working at once.'
                        : 'This device stops syncing at once.',
                  ),
                ],
              ),
              _button(
                'confirm',
                confirming.action == ClientAction.rotate
                    ? 'Rotate now'
                    : 'Revoke now',
                () {
                  if (confirming.action == ClientAction.rotate) {
                    _tokenOrigin = '#$id [data-action="rotate"]';
                  }
                  _c.confirm();
                },
              ),
              _button('cancel', 'Cancel', () {
                _c.cancel();
                focusAfterPaint(
                  '#$id [data-action="${confirming.action.name}"]',
                );
              }),
            ] else ...[
              if (row.canRotate)
                _button(
                  'rotate',
                  'Rotate token',
                  () => ask(ClientAction.rotate),
                ),
              _button('revoke', 'Revoke', () => ask(ClientAction.revoke)),
            ],
          ]),
      ],
    );
  }

  Component _links() {
    final results = _c.results;
    return section(
      classes: 'links',
      attributes: {'data-test': 'links'},
      [
        if (component.demo case final demo?) demo.saveForm,
        _searchForm(),
        _listTools(),
        if (results != null)
          p(
            classes: 'result-count',
            attributes: {'data-test': 'result-count', 'role': 'status'},
            [
              Component.text(switch (results.length) {
                0 => 'No link matches the search.',
                1 => '1 link matches${_c.moreResults ? ' so far' : ''}.',
                final n =>
                  '${groupedNumber(n)} links match'
                      '${_c.moreResults ? ' so far' : ''}.',
              }),
            ],
          )
        else if (_c.pager.length == 0)
          p(
            attributes: {'data-test': 'no-links'},
            [
              Component.text(
                'No links saved yet. Save a page from the extension or a connected device.',
              ),
            ],
          ),
        if (results == null && _c.pager.length > 0) _window(),
        if (results != null && results.isNotEmpty)
          ul(classes: 'stories', [
            for (final (i, row) in results.indexed) _linkItem(row, i),
          ]),
        if (results != null && _c.moreResults)
          _button('more-results', 'Show more', () {
            _c.showMoreResults();
          }),
        if (results == null && _c.moreFailed)
          div(classes: 'actions', [
            p([Component.text('The server did not answer.')]),
            _button('more-links', 'Try again', () {
              _c.loadShown();
            }),
          ]),
      ],
    );
  }

  /// The main list: the rows near the window, and the space of the other
  /// rows above and below them (GH108-AC12).
  Component _window() {
    final count = _c.pager.length;
    final end = _c.shown.end < count ? _c.shown.end : count;
    final first = _c.shown.first < end ? _c.shown.first : 0;
    // The Content Security Policy of the server refuses a style attribute.
    // The height of an empty drawing is an attribute of its own.
    Component space(String name, int rows) => svg(
      key: ValueKey(name),
      [],
      attributes: {
        'width': '1',
        'height': '${rows * _c.rowHeight}',
        'aria-hidden': 'true',
      },
    );
    return div(
      classes: 'window',
      attributes: {'data-window': 'links', 'data-count': '$count'},
      [
        space('above', first),
        ul(classes: 'stories', key: const ValueKey('rows'), [
          for (var i = first; i < end; i++)
            switch (_c.pager[i]) {
              final link? => _linkItem(
                LinkRow(link),
                i,
                key: ValueKey(link.normalizedUrl),
              ),
              // Its page loads.
              null => li(
                key: ValueKey(i),
                classes: 'link',
                attributes: {'aria-busy': 'true'},
                [],
              ),
            },
        ]),
        space('below', count - end),
      ],
    );
  }

  /// The search field and the filters (GH-99). Search sends the form to
  /// the controller, which runs `account.findLinks`.
  Component _searchForm() {
    final draft = _form;
    Component field(String id, String text, Component control) =>
        div(classes: 'field', [
          label(htmlFor: id, [Component.text(text)]),
          control,
        ]);
    Component textInput(
      String id,
      String value,
      void Function(String value) onInput, {
      String placeholder = '',
      InputType type = InputType.text,
    }) => input<String>(
      id: id,
      type: type,
      value: value,
      attributes: {
        'autocomplete': 'off',
        'data-test': id,
        if (placeholder.isNotEmpty) 'placeholder': placeholder,
      },
      onInput: onInput,
    );
    Component choice(
      String id,
      String current,
      List<(String, String)> options,
      void Function(String value) onChange,
    ) => select(
      id: id,
      attributes: {'data-test': id},
      onChange: (values) => onChange(values.isEmpty ? '' : values.first),
      [
        for (final (value, text) in options)
          option(value: value, selected: value == current, [
            Component.text(text),
          ]),
      ],
    );
    String flag(bool? value) => switch (value) {
      null => '',
      true => 'yes',
      false => 'no',
    };
    bool? readFlag(String value) => switch (value) {
      'yes' => true,
      'no' => false,
      _ => null,
    };
    const flags = [('', 'Any'), ('yes', 'Yes'), ('no', 'No')];
    return form(
      key: ValueKey(_c.linksAddress),
      classes: 'search',
      attributes: {'data-test': 'search', 'role': 'search'},
      events: {
        'submit': (event) {
          event.preventDefault();
          final next = _form;
          _draft = null;
          _c.find(next);
        },
      },
      [
        div(classes: 'search-box', [
          icon('search'),
          label(htmlFor: 'search-text', classes: 'hidden', [
            Component.text('Search saved links'),
          ]),
          textInput(
            'search-text',
            draft.text,
            (v) => _edit((f) => f.copyWith(text: v)),
            placeholder: 'Search saved links',
            type: InputType.search,
          ),
          button(
            type: ButtonType.submit,
            classes: 'submit',
            disabled: _c.busy,
            attributes: {
              'data-action': 'search',
              'aria-label': 'Search',
              'title': 'Search',
            },
            [icon('arrow')],
          ),
        ]),
        details(
          attributes: {
            'data-test': 'filters',
            if (_hasFilters(draft)) 'open': '',
          },
          [
            summary([icon('filter'), Component.text('Filters')]),
            div(classes: 'filters', [
              field(
                'search-state',
                'Reading state',
                choice(
                  'search-state',
                  draft.state.name,
                  [
                    for (final state in SearchState.values)
                      (
                        state.name,
                        switch (state) {
                          SearchState.all => 'All',
                          SearchState.unread => 'Unread',
                          SearchState.read => 'Read',
                          SearchState.archived => 'Archived',
                        },
                      ),
                  ],
                  (v) => _edit(
                    (f) => f.copyWith(
                      state:
                          SearchState.values.asNameMap()[v] ?? SearchState.all,
                    ),
                  ),
                ),
              ),
              field(
                'search-tags',
                'Tags',
                textInput(
                  'search-tags',
                  draft.tags.join(', '),
                  (v) => _edit(
                    (f) => f.copyWith(
                      tags: [
                        for (final tag in v.split(','))
                          if (tag.trim().isNotEmpty) tag.trim(),
                      ],
                    ),
                  ),
                  placeholder: 'travel, food',
                ),
              ),
              field(
                'search-highlights',
                'Has highlights',
                choice(
                  'search-highlights',
                  flag(draft.hasHighlights),
                  flags,
                  (v) => _edit(
                    (f) => f.copyWith(hasHighlights: () => readFlag(v)),
                  ),
                ),
              ),
              field(
                'search-article',
                'Has article text',
                choice(
                  'search-article',
                  flag(draft.hasArticle),
                  flags,
                  (v) =>
                      _edit((f) => f.copyWith(hasArticle: () => readFlag(v))),
                ),
              ),
              field(
                'search-source',
                'Source',
                choice(
                  'search-source',
                  draft.source ?? '',
                  [
                    ('', 'Any'),
                    for (final source in LinkSource.values)
                      (source.name, source.name),
                  ],
                  (v) => _edit(
                    (f) => f.copyWith(source: () => v.isEmpty ? null : v),
                  ),
                ),
              ),
              field(
                'search-from',
                'Saved from',
                textInput(
                  'search-from',
                  draft.from == null ? '' : dayText(draft.from!),
                  (v) =>
                      _edit((f) => f.copyWith(from: () => readDay(v.trim()))),
                  // A text field: Jaspr reads a date field as a number, and
                  // an empty date field then throws (GH-99).
                  placeholder: 'YYYY-MM-DD',
                ),
              ),
              field(
                'search-to',
                'Saved to',
                textInput(
                  'search-to',
                  draft.to == null ? '' : dayText(draft.to!),
                  (v) => _edit((f) => f.copyWith(to: () => readDay(v.trim()))),
                  // A text field: Jaspr reads a date field as a number, and
                  // an empty date field then throws (GH-99).
                  placeholder: 'YYYY-MM-DD',
                ),
              ),
              field(
                'search-attr',
                'Attribute path',
                textInput(
                  'search-attr',
                  draft.attributePath,
                  (v) => _edit((f) => f.copyWith(attributePath: v)),
                  placeholder: 'goodlinks.fields.author',
                ),
              ),
              field(
                'search-value',
                'Attribute value',
                textInput(
                  'search-value',
                  draft.attributeValue,
                  (v) => _edit((f) => f.copyWith(attributeValue: v)),
                  placeholder: 'Ada',
                ),
              ),
            ]),
          ],
        ),
      ],
    );
  }

  static bool _hasFilters(WebSearch form) =>
      form.tags.isNotEmpty ||
      form.hasHighlights != null ||
      form.hasArticle != null ||
      form.source != null ||
      form.from != null ||
      form.to != null ||
      form.attributePath.trim().isNotEmpty;

  /// The archive view: each archived link with Delete and a check box,
  /// "Select all", and "Delete selected" (GH69-AC6, GH69-AC7).
  Component _archive() {
    final rows = _c.archived ?? const <LinkRow>[];
    final question = _c.deleteQuestion;
    final allSelected = rows.isNotEmpty && _c.selected.length == rows.length;
    return section(
      classes: 'links archive',
      attributes: {'data-test': 'archive'},
      [
        div(classes: 'actions', [
          _button('close-archive', 'Back to saved links', _c.closeArchive),
        ]),
        if (question != null)
          div(
            classes: 'warning',
            attributes: {'data-test': 'delete-question', 'role': 'alert'},
            [
              p([Component.text(question)]),
              p([Component.text('This cannot be undone.')]),
              div(classes: 'actions', [
                _button('confirm-delete', 'Delete', () {
                  _c.confirmDelete();
                }),
                _button('cancel-delete', 'Cancel', () {
                  _c.cancelDelete();
                  focusAfterPaint(_archiveOrigin);
                }),
              ]),
            ],
          ),
        if (rows.isEmpty)
          p(
            attributes: {'data-test': 'no-archived'},
            [Component.text('No archived links.')],
          )
        else ...[
          div(classes: 'actions', [
            label([
              input<bool>(
                type: InputType.checkbox,
                checked: allSelected,
                disabled: _c.busy,
                attributes: {'data-action': 'select-all'},
                onChange: (_) => _c.selectAll(),
              ),
              Component.text(' Select all'),
            ]),
            button(
              type: ButtonType.button,
              disabled: _c.busy || _c.selected.isEmpty,
              attributes: {'data-action': 'delete-selected'},
              onClick: () {
                _archiveOrigin = '[data-action="delete-selected"]';
                _c.askDeleteSelected();
                focusAfterPaint('[data-action="cancel-delete"]');
              },
              [
                Component.text(
                  'Delete selected (${groupedNumber(_c.selected.length)})',
                ),
              ],
            ),
          ]),
          ul([
            for (final (i, row) in rows.indexed)
              li(
                id: 'archive-$i',
                classes: 'link archived',
                attributes: {'data-test': 'archived-link', 'data-url': row.url},
                [
                  input<bool>(
                    type: InputType.checkbox,
                    checked: _c.selected.contains(row.key),
                    disabled: _c.busy,
                    attributes: {
                      'data-action': 'select',
                      'aria-label': 'Select ${row.title}',
                    },
                    onChange: (_) => _c.toggleSelected(row.key),
                  ),
                  a(
                    href: row.url,
                    target: Target.blank,
                    attributes: {'rel': 'noopener noreferrer'},
                    [Component.text(row.title)],
                  ),
                  span(classes: 'site', [Component.text(row.site)]),
                  span(classes: 'saved', [Component.text(row.saved)]),
                  _button('delete-one', 'Delete', () {
                    _archiveOrigin = '#archive-$i [data-action="delete-one"]';
                    _c.askDeleteOne(row.key);
                    focusAfterPaint('[data-action="cancel-delete"]');
                  }),
                ],
              ),
          ]),
          if (_c.moreArchived)
            div(classes: 'actions', [
              p([
                Component.text(
                  'Showing ${groupedNumber(rows.length)} archived links.',
                ),
              ]),
              _button('more-archived', 'Show more', () {
                _c.showMoreArchived();
              }),
            ]),
        ],
      ],
    );
  }

  /// The way to the page that backs up and deletes the account (GH-105).
  Component _accountData() => section(
    attributes: {'data-test': 'account-data'},
    [
      sectionTitle('Account data', 'data'),
      p([
        a(
          href: deleteAccountPath,
          attributes: {'data-action': 'open-account-data'},
          [Component.text('Download a backup, or delete your account')],
        ),
      ]),
    ],
  );

  Component _button(String action, String text, void Function() onClick) =>
      button(
        type: ButtonType.button,
        disabled: _c.busy,
        attributes: {'data-action': action},
        onClick: onClick,
        [Component.text(text)],
      );
}
