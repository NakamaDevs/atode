import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'account_data_controller.dart';
import 'app_controller.dart' show groupedNumber, timeText;

/// The page `/delete-account` (GH105-AC2, AC3).
class AccountDataView extends StatefulComponent {
  const AccountDataView(this.controller, {this.signin, super.key});

  final AccountDataController controller;
  final String? signin;

  @override
  State<AccountDataView> createState() => _AccountDataViewState();
}

class _AccountDataViewState extends State<AccountDataView> {
  String _typed = '';

  AccountDataController get _c => component.controller;

  @override
  void initState() {
    super.initState();
    _c.onChange = () => setState(() {});
    _c.start(signin: component.signin);
  }

  @override
  Component build(BuildContext context) => div(classes: 'app', [
    header([
      h1([
        a(href: '/', [Component.text('Atode')]),
      ]),
      if (_c.phase == DataPhase.signedIn)
        span(
          attributes: {'data-test': 'login'},
          [Component.text('Signed in as ${_c.name}')],
        ),
    ]),
    if (_c.notice != null)
      p(
        classes: 'notice',
        attributes: {'data-test': 'notice', 'role': 'status'},
        [Component.text(_c.notice!)],
      ),
    ...switch (_c.phase) {
      DataPhase.loading => [
        p([Component.text('Loading…')]),
      ],
      DataPhase.signedOut => [
        section(
          classes: 'sign-in',
          attributes: {'data-test': 'sign-in'},
          [
            h2([Component.text('Back up or delete your account')]),
            p([
              Component.text(
                'Sign in first. Then you can download your data and delete '
                'your account on this page.',
              ),
            ]),
            ..._signInButtons(gitHub: true),
            p(classes: 'help', [
              a(href: '/recover', [
                Component.text('Lost your passkey? Recover your account.'),
              ]),
            ]),
          ],
        ),
      ],
      DataPhase.signedIn => [_backup(), _deletion()],
      DataPhase.deleted => [
        section(
          attributes: {'data-test': 'deleted'},
          [
            h2([Component.text('Your account is deleted')]),
            p([
              Component.text(
                'Your account and its data are gone from the database of '
                'this server. Copies on your devices and in your own backups '
                'stay until you delete them.',
              ),
            ]),
          ],
        ),
      ],
    },
  ]);

  List<Component> _signInButtons({required bool gitHub}) => [
    button(
      type: ButtonType.button,
      classes: 'button primary',
      disabled: _c.busy || !_c.passkeysSupported,
      attributes: {'data-action': 'sign-in-passkey'},
      onClick: _c.signInWithPasskey,
      [Component.text('Sign in with a passkey')],
    ),
    if (gitHub)
      a(
        href:
            '/auth/github/start?return='
            '${Uri.encodeQueryComponent(deleteAccountPath)}',
        classes: 'button',
        attributes: {'data-action': 'sign-in'},
        [Component.text('Sign in with GitHub')],
      ),
  ];

  Component _backup() {
    final export = _c.export;
    return section(
      attributes: {'data-test': 'backup'},
      [
        h2([Component.text('1. Download a backup')]),
        p([
          Component.text(
            'Get one zip file with all your data: links, notes, highlights, '
            'saved page text, and account details. To restore it, unpack '
            'the file and run atode restore on the folder.',
          ),
        ]),
        if (export.state == 'running')
          p(
            attributes: {'data-test': 'export-running', 'role': 'status'},
            [
              Component.text(
                'The server makes your backup: '
                '${groupedNumber(export.links)} links until now…',
              ),
            ],
          ),
        if (export.state == 'failed')
          p(
            attributes: {'data-test': 'export-failed', 'role': 'status'},
            [Component.text('The backup failed. Try again.')],
          ),
        if (export.state == 'ready')
          // A form, so the browser sends the Origin that the server checks.
          form(
            action: '/account/export',
            method: FormMethod.post,
            classes: 'add-client',
            attributes: {'data-test': 'export-ready'},
            [
              button(
                type: ButtonType.submit,
                classes: 'button primary',
                attributes: {'data-action': 'download-backup'},
                [
                  Component.text(
                    'Download the backup (${sizeText(export.bytes ?? 0)})',
                  ),
                ],
              ),
              if (export.expiresAt case final end?)
                span(classes: 'dates', [
                  Component.text('Available until ${timeText(end)}'),
                ]),
            ],
          ),
        if (export.state != 'running')
          div(classes: 'add-client', [
            button(
              type: ButtonType.button,
              classes: export.state == 'ready' ? 'button' : 'button primary',
              disabled: _c.busy,
              attributes: {'data-action': 'make-backup'},
              onClick: _c.makeBackup,
              [
                Component.text(
                  export.state == 'ready'
                      ? 'Make a new backup'
                      : 'Make a backup',
                ),
              ],
            ),
          ]),
      ],
    );
  }

  Component _deletion() => section(
    attributes: {'data-test': 'account-deletion'},
    [
      h2([Component.text('2. Delete your account')]),
      p([
        strong([Component.text('You cannot undo this.')]),
        Component.text(' Download a backup first if you want your data.'),
      ]),
      p([
        Component.text(
          'This deletes your links, notes, highlights, and saved page text, '
          'and your devices, passkeys, and recovery details from this '
          'server. Your devices stop syncing at once.',
        ),
      ]),
      p(classes: 'help', [
        Component.text(
          'Copies on your devices and in your own backups stay. Database '
          'backups of the server can keep a copy for a limited time.',
        ),
      ]),
      if (_c.freshSignIn)
        form(
          classes: 'add-client',
          events: {
            'submit': (event) {
              event.preventDefault();
              _c.deleteAccount(_typed);
            },
          },
          [
            label(htmlFor: 'delete-account-input', [
              Component.text('Type ${_c.name} to confirm'),
            ]),
            input<String>(
              id: 'delete-account-input',
              type: InputType.text,
              attributes: {
                'autocomplete': 'off',
                'spellcheck': 'false',
                'data-test': 'delete-account-input',
              },
              onInput: (value) => _typed = value,
            ),
            button(
              type: ButtonType.submit,
              classes: 'button destructive',
              disabled: _c.busy,
              attributes: {'data-action': 'delete-account'},
              [Component.text('Delete my account')],
            ),
          ],
        )
      else
        div(
          attributes: {'data-test': 'sign-in-again'},
          [
            p([
              Component.text(
                'To protect your account, sign in again before you delete it.',
              ),
            ]),
            div(classes: 'actions', _signInButtons(gitHub: _c.hasGitHub)),
          ],
        ),
    ],
  );
}
