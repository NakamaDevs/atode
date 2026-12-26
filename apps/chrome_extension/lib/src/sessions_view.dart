import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'action_button.dart';
import 'navigation_icons.dart';
import 'sessions_controller.dart';

/// The view Sessions of the popup (GH-109, GH-134), rendered from
/// [SessionsController.state].
class SessionsView extends StatelessComponent {
  const SessionsView(this.controller, {super.key});

  final SessionsController controller;

  @override
  Component build(BuildContext context) {
    final state = controller.state;
    final sessions = state.sessions;
    if (sessions == null) {
      // While a step runs, the save part says "Working…".
      return state.busy
          ? Component.empty()
          : actionButton('retry-sessions', [
              Component.text('Try again'),
            ], controller.load);
    }
    if (sessions.isEmpty) {
      return p(
        classes: 'sync',
        attributes: {'data-test': 'no-sessions'},
        [Component.text('No sessions saved yet.')],
      );
    }
    return ul(classes: 'session-list', [
      for (final row in sessions)
        li(
          classes: 'session',
          attributes: {'data-test': 'session-row', 'data-tag': row.tag},
          [
            span(
              classes: 'stack',
              attributes: {'aria-hidden': 'true'},
              [
                span(classes: 'stack-card', [icon('sessions')]),
              ],
            ),
            span(classes: 'story-title', [Component.text(row.name)]),
            actionButton(
              'open-session',
              [
                Component.text(
                  row.count == 1 ? 'Open 1 tab' : 'Open ${row.count} tabs',
                ),
              ],
              () => controller.open(row),
              waits: state.busy,
            ),
          ],
        ),
    ]);
  }
}
