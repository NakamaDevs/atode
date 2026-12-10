import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'app_controller.dart';

/// The web app, rendered from [AppController]. It holds no logic of its
/// own: every action goes to the controller.
class AppView extends StatefulComponent {
  const AppView(this.controller, {this.signin, super.key});

  final AppController controller;

  /// The `signin` query parameter of the page address.
  final String? signin;

  @override
  State<AppView> createState() => _AppViewState();
}

class _AppViewState extends State<AppView> {
  String _label = '';

  AppController get _c => component.controller;

  @override
  void initState() {
    super.initState();
    _c.onChange = () => setState(() {});
    _c.start(signin: component.signin);
  }

  @override
  Component build(BuildContext context) => div(classes: 'app', [
    header([
      h1([Component.text('Atode')]),
      if (_c.phase == Phase.signedIn)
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
      Phase.loading => [
        p([Component.text('Loading…')]),
      ],
      Phase.signedOut => [_signIn()],
      Phase.signedIn => [
        if (_c.shownToken != null) _tokenPanel(),
        _clients(),
        _links(),
      ],
    },
  ]);

  Component _signIn() => section(
    classes: 'sign-in',
    attributes: {'data-test': 'sign-in'},
    [
      p([Component.text('Sign in to see your saved links and your devices.')]),
      a(
        href: '/auth/github/start',
        classes: 'button primary',
        attributes: {'data-action': 'sign-in'},
        [Component.text('Sign in with GitHub')],
      ),
    ],
  );

  Component _tokenPanel() => section(
    classes: 'token-panel',
    attributes: {'data-test': 'token-panel', 'role': 'alert'},
    [
      h2([Component.text('Token for ${_c.shownTokenLabel}')]),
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
        _button('close-token', 'Done', _c.closeToken),
      ]),
    ],
  );

  Component _clients() => section(
    classes: 'clients',
    attributes: {'data-test': 'clients'},
    [
      h2([Component.text('Devices')]),
      if (_c.clients.isEmpty)
        p([Component.text('No devices yet.')])
      else
        ul([for (final row in _c.clients) _client(row)]),
      form(
        classes: 'add-client',
        events: {
          'submit': (event) {
            event.preventDefault();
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

  Component _client(ClientRow row) {
    final confirming = _c.confirming;
    final asking = confirming != null && confirming.id == row.id;
    return li(
      classes: row.revoked ? 'client revoked' : 'client',
      attributes: {'data-test': 'client', 'data-label': row.label},
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.label)]),
          span(classes: 'dates', [
            Component.text('Added ${row.created} · last used ${row.lastUsed}'),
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
              span([
                Component.text(
                  confirming.action == ClientAction.rotate
                      ? 'The old token stops working at once.'
                      : 'This device stops syncing at once.',
                ),
              ]),
              _button(
                'confirm',
                confirming.action == ClientAction.rotate
                    ? 'Rotate now'
                    : 'Revoke now',
                _c.confirm,
              ),
              _button('cancel', 'Cancel', _c.cancel),
            ] else ...[
              _button(
                'rotate',
                'Rotate token',
                () => _c.ask(row.id, ClientAction.rotate),
              ),
              _button(
                'revoke',
                'Revoke',
                () => _c.ask(row.id, ClientAction.revoke),
              ),
            ],
          ]),
      ],
    );
  }

  Component _links() => section(
    classes: 'links',
    attributes: {'data-test': 'links'},
    [
      h2([Component.text('Saved links')]),
      if (_c.links.isEmpty)
        p(
          attributes: {'data-test': 'no-links'},
          [Component.text('No links saved yet.')],
        )
      else
        ul([
          for (final row in _c.links)
            li(
              classes: 'link ${row.state}',
              attributes: {'data-test': 'link', 'data-url': row.url},
              [
                a(
                  href: row.url,
                  target: Target.blank,
                  attributes: {'rel': 'noopener noreferrer'},
                  [Component.text(row.title)],
                ),
                span(classes: 'site', [Component.text(row.site)]),
                span(classes: 'saved', [Component.text(row.saved)]),
                span(classes: 'state', [Component.text(row.state)]),
              ],
            ),
        ]),
      if (_c.links.length == shownLinks)
        p([Component.text('Showing the newest $shownLinks links.')]),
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
