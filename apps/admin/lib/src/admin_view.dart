import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'admin_controller.dart';

/// The admin app, rendered from [AdminController]. It holds no logic of its
/// own: every action goes to the controller.
class AdminView extends StatefulComponent {
  const AdminView(this.controller, {this.signin, super.key});

  final AdminController controller;

  /// The `signin` query parameter of the page address.
  final String? signin;

  @override
  State<AdminView> createState() => _AdminViewState();
}

class _AdminViewState extends State<AdminView> {
  AdminController get _c => component.controller;

  String _note = '';

  @override
  void initState() {
    super.initState();
    _c.onChange = () => setState(() {});
    _c.start(signin: component.signin);
  }

  @override
  Component build(BuildContext context) => div(classes: 'app', [
    header([
      h1([Component.text('Atode admin')]),
      if (_c.phase == AdminPhase.signedIn)
        form(
          action: '/auth/sign-out',
          method: FormMethod.post,
          attributes: {'data-test': 'sign-out-form'},
          [
            span(
              attributes: {'data-test': 'login'},
              [Component.text(_c.login)],
            ),
            button(
              type: ButtonType.submit,
              attributes: {'data-action': 'sign-out'},
              [Component.text('Sign out')],
            ),
          ],
        ),
    ]),
    if (_c.notice != null)
      p(
        classes: 'notice',
        attributes: {'data-test': 'notice', 'role': 'status'},
        [Component.text(_c.notice!)],
      ),
    ...switch (_c.phase) {
      AdminPhase.loading => [
        p([Component.text('Loading…')]),
      ],
      AdminPhase.signedOut || AdminPhase.notAdmin => [_signIn()],
      AdminPhase.signedIn => [
        if (_c.shownLink != null) _linkPanel(),
        if (_c.opened == null) ...[
          _accounts(),
          if (_c.invitesOffered) _invites(),
        ] else
          _devices(),
      ],
    },
  ]);

  Component _signIn() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'sign-in'},
    [
      p([Component.text('Sign in with an admin GitHub account.')]),
      a(
        href: '/auth/github/start',
        classes: 'button primary',
        attributes: {'data-action': 'sign-in'},
        [Component.text('Sign in with GitHub')],
      ),
    ],
  );

  Component _accounts() => section(
    classes: 'accounts',
    attributes: {'data-test': 'accounts'},
    [
      h2([Component.text('Accounts')]),
      if (_c.accounts.isEmpty)
        p([Component.text('No accounts.')])
      else
        table([
          thead([
            tr([
              th([Component.text('GitHub login')]),
              th([Component.text('Created')]),
              th(classes: 'number', [Component.text('Links')]),
              th(classes: 'number', [Component.text('Devices')]),
              th([]),
            ]),
          ]),
          tbody([
            for (final row in _c.accounts)
              tr(
                attributes: {'data-test': 'account', 'data-login': row.login},
                [
                  td(classes: 'login', [Component.text(row.login)]),
                  td([Component.text(row.created)]),
                  td(classes: 'number', [Component.text('${row.links}')]),
                  td(classes: 'number', [Component.text('${row.clients}')]),
                  td([_button('open', 'Devices', () => _c.open(row))]),
                ],
              ),
          ]),
        ]),
      if (_c.hasMore)
        div(classes: 'actions more', [
          _button('more', 'Show more accounts', _c.loadMore),
        ]),
    ],
  );

  Component _linkPanel() => section(
    classes: 'token-panel',
    attributes: {'data-test': 'invite-link-panel', 'role': 'alert'},
    [
      h2([Component.text('Invite link: ${_c.shownLinkFor}')]),
      p(classes: 'warning', [
        Component.text('You will not see this link again.'),
        Component.text(
          ' Send it to the person in a private message. It works one '
          'time, for 7 days.',
        ),
      ]),
      code(
        attributes: {'data-test': 'invite-link'},
        [Component.text(_c.shownLink!)],
      ),
      div(classes: 'actions', [
        _button('copy-link', _c.linkCopied ? 'Copied' : 'Copy', _c.copyLink),
        _button('close-link', 'Done', _c.closeLink),
      ]),
    ],
  );

  Component _invites() => section(
    classes: 'invites',
    attributes: {'data-test': 'invites'},
    [
      h2([Component.text('Invites')]),
      p([
        Component.text(
          'An invite link lets one new person make an account with a '
          'passkey.',
        ),
      ]),
      form(
        classes: 'add-client',
        events: {
          'submit': (event) {
            event.preventDefault();
            _c.createInvite(_note);
          },
        },
        [
          label(htmlFor: 'invite-note', [Component.text('Note')]),
          input<String>(
            id: 'invite-note',
            type: InputType.text,
            attributes: {
              'maxlength': '100',
              'placeholder': 'Who is it for?',
              'autocomplete': 'off',
              'data-test': 'invite-note',
            },
            onInput: (value) => _note = value,
          ),
          button(
            type: ButtonType.submit,
            disabled: _c.busy,
            attributes: {'data-action': 'create-invite'},
            [Component.text('Make an invite link')],
          ),
        ],
      ),
      if (_c.invites.isEmpty)
        p([Component.text('No invites.')])
      else
        ul([for (final row in _c.invites) _invite(row)]),
    ],
  );

  Component _invite(InviteRow row) {
    final asking = _c.cancelingInvite == row.id;
    return li(
      classes: row.canCancel ? 'client' : 'client revoked',
      attributes: {
        'data-test': 'invite',
        'data-note': row.note,
        'data-state': row.state,
      },
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.note)]),
          span(classes: 'dates', [
            Component.text(
              '${row.recovery ? 'Recovery · ' : ''}'
              'Made ${row.created} · ends ${row.ends} · ',
            ),
          ]),
          span(classes: 'state', [Component.text(row.state)]),
        ]),
        if (row.canCancel)
          div(classes: 'actions', [
            if (asking) ...[
              span([Component.text('The link stops working at once.')]),
              _button(
                'confirm-cancel-invite',
                'Cancel the invite',
                _c.confirmCancelInvite,
              ),
              _button('keep-invite', 'Keep it', _c.keepInvite),
            ] else
              _button(
                'cancel-invite',
                'Cancel',
                () => _c.askCancelInvite(row.id),
              ),
          ]),
      ],
    );
  }

  Component _devices() {
    final account = _c.opened!;
    return section(
      classes: 'devices',
      attributes: {'data-test': 'devices', 'data-login': account.login},
      [
        div(classes: 'actions', [
          _button('back', '← Accounts', _c.back),
          // For a person who lost every passkey (GH53-AC13).
          if (_c.invitesOffered)
            _button(
              'create-recovery-invite',
              'Make a recovery link',
              _c.createRecoveryInvite,
            ),
        ]),
        h2([Component.text('Devices of ${account.login}')]),
        if (_c.devices.isEmpty)
          p([Component.text('No devices.')])
        else
          ul([for (final row in _c.devices) _device(row)]),
      ],
    );
  }

  Component _device(DeviceRow row) {
    final asking = _c.confirming == row.id;
    return li(
      classes: row.revoked ? 'client revoked' : 'client',
      attributes: {'data-test': 'device', 'data-label': row.label},
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.label)]),
          span(classes: 'dates', [
            Component.text('Added ${row.created} · last used ${row.lastUsed}'),
          ]),
          if (row.revoked) ...[
            Component.text(' · '),
            span(
              classes: 'state',
              attributes: {'data-test': 'revoked'},
              [Component.text('revoked ${row.revokedText}')],
            ),
          ],
        ]),
        if (!row.revoked)
          div(classes: 'actions', [
            if (asking) ...[
              span([Component.text('This device stops syncing at once.')]),
              _button('confirm', 'Revoke now', _c.confirm),
              _button('cancel', 'Cancel', _c.cancel),
            ] else
              _button('revoke', 'Revoke', () => _c.ask(row.id)),
          ]),
      ],
    );
  }

  Component _button(String action, String text, void Function() onClick) =>
      button(
        type: ButtonType.button,
        disabled: _c.busy,
        attributes: {'data-action': action},
        onClick: onClick,
        [Component.text(text)],
      );
}
