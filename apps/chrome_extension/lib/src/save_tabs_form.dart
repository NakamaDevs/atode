import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'action_button.dart';
import 'session_service.dart';
import 'sessions_controller.dart';

/// "Save all tabs" with the optional name of the session (GH-109). Both
/// views of the popup show it (GH134-AC1).
class SaveTabsForm extends StatelessComponent {
  const SaveTabsForm(this.controller, {super.key});

  final SessionsController controller;

  @override
  Component build(BuildContext context) {
    final state = controller.state;
    return div(classes: 'save-tabs', [
      div(classes: 'line', [
        input<String>(
          type: InputType.text,
          value: state.name,
          attributes: {
            'data-test': 'session-name',
            'placeholder': 'Session name (optional)',
            'aria-label': 'Session name',
            'maxlength': '$maxSessionName',
          },
          onInput: controller.typed,
        ),
        actionButton(
          'save-tabs',
          [Component.text('Save all tabs')],
          () => controller.save(name: controller.state.name),
          waits: state.busy,
        ),
      ]),
      if (state.busy)
        p(classes: 'sync', [Component.text('Working…')])
      else if (state.notice != null)
        p(
          classes: 'notice',
          attributes: {'data-test': 'session-notice', 'role': 'status'},
          [Component.text(state.notice!)],
        ),
      if (state.savedTag case final String tag)
        actionButton(
          'view-session',
          [Component.text('Open session')],
          () => controller.openWeb(tag: tag),
          waits: state.busy,
        ),
    ]);
  }
}
