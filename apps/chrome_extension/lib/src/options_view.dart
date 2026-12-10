import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'options_controller.dart';

/// The options page, rendered from [OptionsController.state].
class OptionsView extends StatefulComponent {
  const OptionsView(this.controller, {super.key});

  final OptionsController controller;

  @override
  State<OptionsView> createState() => _OptionsViewState();
}

class _OptionsViewState extends State<OptionsView> {
  var _serverUrl = '';
  var _token = '';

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
      h1([Component.text('Atode sync')]),
      p([
        Component.text(
          'Links you save here go to your Atode server, and links saved '
          'elsewhere come back. Without a server, links stay in this browser.',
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
        if (state.signedInText != null)
          button(
            attributes: {'data-action': 'sign-out'},
            disabled: state.busy,
            onClick: controller.turnOff,
            [Component.text('Sign out')],
          ),
      ]),
      p(classes: 'hint', [
        Component.text(
          'Sign in opens a window of your Atode server. You sign in there '
          'with a passkey or with GitHub.',
        ),
      ]),
      h2([Component.text('Use a token instead')]),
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
              'This browser is signed in. Leave the token empty to keep the '
              'sign-in. Paste a new token to change it.',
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
        button(
          attributes: {'data-action': 'turn-off'},
          disabled: state.busy,
          onClick: controller.turnOff,
          [Component.text('Turn off sync')],
        ),
      ]),
      if (state.busy) p([Component.text('Checking…')]),
      if (state.notice != null)
        p(
          classes: 'notice',
          attributes: {'data-test': 'notice'},
          [Component.text(state.notice!)],
        ),
      p(classes: 'hint', [
        Component.text(
          'For a token: make one for this browser in the Atode web app. It works one '
          'time: the extension trades it for a sign-in that stays in this '
          'Chrome profile only. Use https for a server that is not on this '
          'computer.',
        ),
      ]),
    ]);
  }
}
