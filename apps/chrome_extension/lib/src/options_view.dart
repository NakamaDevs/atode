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
      label(htmlFor: 'token', [Component.text('API token')]),
      input<String>(
        id: 'token',
        type: InputType.password,
        value: _token,
        attributes: {'data-test': 'token', 'autocomplete': 'off'},
        onInput: (value) => _token = value,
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
          'The token is stored in this Chrome profile only. Use https for a '
          'server that is not on this computer.',
        ),
      ]),
    ]);
  }
}
