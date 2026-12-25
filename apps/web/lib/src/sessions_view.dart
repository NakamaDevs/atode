import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'app_controller.dart';
import 'browser_navigation.dart';
import 'navigation_icons.dart';
import 'navigation_link.dart';
import 'sessions_controller.dart';

/// The Sessions page (GH-109 part 2), rendered from
/// [AppController.sessions].
class SessionsView extends StatefulComponent {
  const SessionsView(this.controller, {required this.linkItem, super.key});

  final AppController controller;

  /// Renders one link as the saved links do.
  final Component Function(LinkRow row, int index) linkItem;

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
          p(classes: 'intro', [
            Component.text(
              'Tabs saved together. Each page also stays in Saved links.',
            ),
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
            ul(classes: 'groups', [
              for (final (i, row) in _c.rows.indexed) _session(row, i),
            ]),
          if (_c.rows.length == shownSessions)
            p([Component.text('Showing the newest $shownSessions sessions.')]),
        ] else ...[
          p(classes: 'intro', [
            Component.text('${current.countText}, saved ${current.saved}'),
          ]),
          div(classes: 'actions session-actions', _actions(current)),
          ..._edit(current),
          ul(classes: 'stories', [
            for (final (i, row) in _c.links.indexed) component.linkItem(row, i),
          ]),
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

  Component _session(SessionRow row, int index) => li(
    classes: 'session',
    attributes: {'data-test': 'session', 'data-tag': row.tag},
    [
      navigationLink(
        component.controller,
        'session-$index',
        SessionsController.address(row.tag),
        [
          span(
            classes: 'stack',
            attributes: {'aria-hidden': 'true'},
            [
              span(classes: 'stack-card', [icon('sessions')]),
            ],
          ),
          span(classes: 'story-copy', [
            span(classes: 'story-title', [Component.text(row.name)]),
            span(classes: 'meta', [
              Component.text('${row.countText} · ${row.saved}'),
            ]),
          ]),
          icon('forward'),
        ],
        classes: 'group',
        attributes: {'data-action': 'open-session'},
      ),
    ],
  );

  List<Component> _actions(SessionRow row) => [
    _button('rename-session', 'Rename', () {
      _name = row.name;
      _c.startRename(row.tag);
      focusAfterPaint('[data-test="session-name"]');
    }),
    _button('remove-session', 'Remove session', () {
      _c.askRemove(row.tag);
      focusAfterPaint('[data-action="cancel-session"]');
    }),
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
        _button('cancel-session', 'Cancel', () {
          _c.cancel();
          focusAfterPaint('[data-action="rename-session"]');
        }),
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
            _button('cancel-session', 'Cancel', () {
              _c.cancel();
              focusAfterPaint('[data-action="remove-session"]');
            }),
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
