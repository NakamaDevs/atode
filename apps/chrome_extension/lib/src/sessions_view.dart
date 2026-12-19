import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'session_service.dart';
import 'sessions_controller.dart';

/// The sessions part of the popup (GH-109), rendered from
/// [SessionsController.state].
class SessionsView extends StatefulComponent {
  const SessionsView(this.controller, {super.key});

  final SessionsController controller;

  @override
  State<SessionsView> createState() => _SessionsViewState();
}

class _SessionsViewState extends State<SessionsView> {
  var _name = '';

  @override
  void initState() {
    super.initState();
    final controller = component.controller;
    controller.onChange = () => setState(() => _name = controller.state.name);
  }

  @override
  Component build(BuildContext context) {
    final controller = component.controller;
    final state = controller.state;
    final sessions = state.sessions;
    return div(classes: 'sessions', [
      input<String>(
        type: InputType.text,
        value: _name,
        attributes: {
          'data-test': 'session-name',
          'placeholder': 'Session name (optional)',
          'aria-label': 'Session name',
          'maxlength': '$maxSessionName',
        },
        onInput: (value) => _name = value,
      ),
      div(classes: 'actions', [
        _button(
          'save-tabs',
          'Save all tabs',
          () => controller.save(name: _name),
        ),
        _button('sessions', 'Sessions', controller.load),
        _button('open-atode', 'Open Atode', controller.openWeb),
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
        div(classes: 'actions', [
          _button(
            'view-session',
            'Open session',
            () => controller.openWeb(tag: tag),
          ),
        ]),
      if (sessions != null && sessions.isEmpty)
        p(
          classes: 'sync',
          attributes: {'data-test': 'no-sessions'},
          [Component.text('No sessions saved yet.')],
        )
      else if (sessions != null)
        ul(classes: 'session-list', [
          for (final row in sessions)
            li(
              classes: 'session',
              attributes: {'data-test': 'session-row', 'data-tag': row.tag},
              [
                span(classes: 'label', [Component.text(row.name)]),
                _button(
                  'open-session',
                  row.count == 1 ? 'Open 1 tab' : 'Open ${row.count} tabs',
                  () => controller.open(row),
                ),
              ],
            ),
        ]),
    ]);
  }

  Component _button(String action, String label, void Function() onClick) =>
      button(
        attributes: {'data-action': action},
        disabled: component.controller.state.busy,
        onClick: onClick,
        [Component.text(label)],
      );
}
