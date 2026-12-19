import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'app_controller.dart';
import 'sessions_controller.dart';

/// The Sessions page (GH-109 part 2), rendered from
/// [AppController.sessions].
class SessionsView extends StatefulComponent {
  const SessionsView(this.controller, {required this.linkItem, super.key});

  final AppController controller;

  /// Renders one link as the saved links do.
  final Component Function(LinkRow row) linkItem;

  @override
  State<SessionsView> createState() => _SessionsViewState();
}

class _SessionsViewState extends State<SessionsView> {
  String _name = '';

  SessionsController get _c => component.controller.sessions;

  @override
  Component build(BuildContext context) {
    final current = _c.current;
    return section(
      classes: 'links sessions',
      attributes: {'data-test': 'sessions'},
      [
        if (current == null) ...[
          h2([Component.text('Sessions')]),
          div(classes: 'actions', [
            _button('close-sessions', 'Back to saved links', _c.close),
          ]),
          if (_c.rows.isEmpty)
            p(
              attributes: {'data-test': 'no-sessions'},
              [
                Component.text(
                  'No sessions yet. "Save all tabs" in the Atode extension '
                  'makes one.',
                ),
              ],
            )
          else
            ul([for (final row in _c.rows) _session(row)]),
          if (_c.rows.length == shownSessions)
            p([Component.text('Showing the newest $shownSessions sessions.')]),
        ] else ...[
          h2(
            attributes: {'data-test': 'session-title'},
            [Component.text(current.name)],
          ),
          p(classes: 'saved', [
            Component.text('${current.countText}, saved ${current.saved}'),
          ]),
          div(classes: 'actions', [
            _button('all-sessions', 'All sessions', () {
              _c.openList();
            }),
            ..._actions(current),
          ]),
          ..._edit(current),
          ul([for (final row in _c.links) component.linkItem(row)]),
          if (_c.more)
            _button('more-session-links', 'Show more', () {
              _c.showMore();
            }),
        ],
        p(classes: 'help', [
          Component.text(
            'To open all tabs of a session in a new window, choose '
            '"Sessions" in the Atode extension.',
          ),
        ]),
      ],
    );
  }

  Component _session(SessionRow row) => li(
    classes: 'session',
    attributes: {'data-test': 'session', 'data-tag': row.tag},
    [
      button(
        type: ButtonType.button,
        classes: 'session-name',
        disabled: component.controller.busy,
        attributes: {'data-action': 'open-session'},
        onClick: () {
          _c.openSession(row.tag);
        },
        [Component.text(row.name)],
      ),
      span(classes: 'saved', [Component.text(row.saved)]),
      span(classes: 'state', [Component.text(row.countText)]),
      ..._actions(row),
      ..._edit(row),
    ],
  );

  List<Component> _actions(SessionRow row) => [
    _button('rename-session', 'Rename', () {
      _name = row.name;
      _c.startRename(row.tag);
    }),
    _button('remove-session', 'Remove session', () => _c.askRemove(row.tag)),
  ];

  /// The rename field or the question of [row], when one is open.
  List<Component> _edit(SessionRow row) => [
    if (_c.renaming == row.tag)
      div(classes: 'actions edit', [
        input<String>(
          type: InputType.text,
          value: _name,
          attributes: {
            'data-test': 'session-name',
            'aria-label': 'Name of the session',
            'maxlength': '100',
          },
          onInput: (value) => _name = value,
        ),
        _button('save-session-name', 'Save', () {
          _c.rename(_name);
        }),
        _button('cancel-session', 'Cancel', _c.cancel),
      ]),
    if (_c.removing == row.tag)
      div(
        classes: 'warning edit',
        attributes: {'data-test': 'remove-question', 'role': 'alert'},
        [
          p([
            Component.text(
              'Remove the session "${row.name}"? '
              '${row.links == 1 ? 'The link stays' : 'The ${groupedNumber(row.links)} links stay'} '
              'in Atode.',
            ),
          ]),
          div(classes: 'actions', [
            _button('confirm-remove-session', 'Remove session', () {
              _c.confirmRemove();
            }),
            _button('cancel-session', 'Cancel', _c.cancel),
          ]),
        ],
      ),
  ];

  Component _button(String action, String text, void Function() onClick) =>
      button(
        type: ButtonType.button,
        disabled: component.controller.busy,
        attributes: {'data-action': action},
        onClick: onClick,
        [Component.text(text)],
      );
}
