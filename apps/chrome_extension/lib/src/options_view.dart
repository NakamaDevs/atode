import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'extension_identity.dart';
import 'navigation_icons.dart';
import 'options_controller.dart';
import 'page_heading.dart';
import 'tab_options.dart';
import 'tab_options_view.dart';

/// The options page, rendered from [OptionsController.state].
class OptionsView extends StatefulComponent {
  const OptionsView(this.controller, {required this.identity, super.key});

  final OptionsController controller;
  final ExtensionIdentity identity;

  @override
  State<OptionsView> createState() => _OptionsViewState();
}

class _OptionsViewState extends State<OptionsView> {
  var _serverUrl = '';
  var _token = '';
  late final _tabs = TabOptionsController(component.controller.backend.send);

  /// Whether the person opened the token section. The page renders again
  /// after each call, and the section must not close then (GH110-AC8).
  var _tokenOpen = false;

  @override
  void initState() {
    super.initState();
    final controller = component.controller;
    _serverUrl = controller.state.serverUrl;
    controller.onChange = () => setState(() {
      _serverUrl = controller.state.serverUrl;
      _token = controller.state.token;
    });
    controller.start();
  }

  @override
  Component build(BuildContext context) {
    final controller = component.controller;
    final state = controller.state;
    return div(classes: 'options', [
      header([brandMark(), PageHeading('Atode settings', component.identity)]),
      section([
        sectionTitle('Sync', 'devices'),
        p([
          Component.text(
            'Links you save here go to your Atode server, and links saved '
            'elsewhere come back. Before you sign in, a save waits in this '
            'browser.',
          ),
        ]),
        label(htmlFor: 'server-url', [Component.text('Server URL')]),
        input<String>(
          id: 'server-url',
          type: InputType.url,
          value: _serverUrl,
          attributes: {
            'data-test': 'server-url',
            'placeholder': OptionsController.defaultServerUrl,
            'autocomplete': 'off',
          },
          onInput: (value) => _serverUrl = value,
        ),
        // "Sign in" is the first action, and the token the second
        // (GH53-AC31).
        if (state.signedInText != null)
          p(
            classes: 'signed-in-as',
            attributes: {'data-test': 'signed-in-as'},
            [Component.text(state.signedInText!)],
          ),
        div(classes: 'actions', [
          button(
            classes: 'primary',
            attributes: {'data-action': 'sign-in'},
            disabled: state.busy,
            onClick: () => controller.signIn(_serverUrl),
            [
              Component.text(
                state.signedInText == null ? 'Sign in' : 'Sign in again',
              ),
            ],
          ),
          // Also for a pasted token, which has no account name.
          if (state.signedIn)
            button(
              attributes: {'data-action': 'sign-out'},
              disabled: state.busy,
              onClick: controller.turnOff,
              [Component.text('Sign out')],
            ),
          // The clients delete nothing: the page signs the person in, offers
          // a backup, and asks for the account name (GH105-AC1).
          if (state.accountDeletionUrl case final deletion?)
            a(
              href: deletion,
              target: Target.blank,
              attributes: {
                'rel': 'noopener noreferrer',
                'data-action': 'delete-account',
              },
              [Component.text('Delete account')],
            ),
        ]),
        p(classes: 'hint', [
          Component.text(
            'Sign in opens a window of your Atode server. You sign in there '
            'with a passkey or with GitHub.',
          ),
        ]),
        if (state.busy) p([Component.text('Checking…')]),
        if (state.notice != null)
          p(
            classes: 'notice',
            attributes: {'data-test': 'notice'},
            [Component.text(state.notice!)],
          ),
      ]),
      TabOptionsView(_tabs),
      section([
        // The token is the last option, and closed (GH110-AC8).
        details(
          open: _tokenOpen,
          attributes: {'data-test': 'token-section'},
          [
            summary(
              events: {
                'click': (event) {
                  event.preventDefault();
                  setState(() => _tokenOpen = !_tokenOpen);
                },
              },
              [icon('key'), Component.text('Use an API token instead')],
            ),
            label(htmlFor: 'token', [Component.text('API token')]),
            input<String>(
              id: 'token',
              type: InputType.password,
              value: _token,
              attributes: {
                'data-test': 'token',
                'autocomplete': 'off',
                if (state.signedIn) 'placeholder': 'Signed in',
              },
              onInput: (value) => _token = value,
            ),
            if (state.signedIn)
              p(
                classes: 'hint',
                attributes: {'data-test': 'signed-in'},
                [
                  Component.text(
                    'This browser is signed in. Leave the token empty to keep '
                    'the sign-in. Paste a new token to change it.',
                  ),
                ],
              ),
            div(classes: 'actions', [
              button(
                attributes: {'data-action': 'save'},
                disabled: state.busy,
                onClick: () => controller.save(_serverUrl, _token),
                [Component.text('Save')],
              ),
            ]),
            p(classes: 'hint', [
              Component.text(
                'Make a token for this browser in the Atode web app. It works '
                'one time: the extension trades it for a sign-in that stays in '
                'this Chrome profile only. Use https for a server that is not '
                'on this computer.',
              ),
            ]),
          ],
        ),
      ]),
    ]);
  }
}
