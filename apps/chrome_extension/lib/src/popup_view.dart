import 'package:jaspr/jaspr.dart';
import 'package:jaspr/dom.dart';

import 'popup_controller.dart';
import 'popup_header.dart';
import 'save_page_button.dart';
import 'sessions_controller.dart';
import 'sessions_view.dart';

/// The popup, rendered from [PopupController.state].
class PopupView extends StatefulComponent {
  const PopupView(this.controller, {super.key});

  final PopupController controller;

  @override
  State<PopupView> createState() => _PopupViewState();
}

class _PopupViewState extends State<PopupView> {
  var _query = '';
  late final _sessions = SessionsController(
    component.controller.backend,
    onSaved: component.controller.refresh,
  );

  @override
  void initState() {
    super.initState();
    component.controller
      ..onChange = (() => setState(() {}))
      ..onSignedOut = _sessions.clear;
    component.controller.start();
  }

  @override
  Component build(BuildContext context) {
    final state = component.controller.state;
    return div(classes: 'popup', [
      PopupHeader(component.controller),
      h1([Component.text('Atode')]),
      if (state.notice != null)
        p(
          classes: 'notice',
          attributes: {'data-test': 'notice'},
          [Component.text(state.notice!)],
        ),
      SavePageButton(component.controller),
      // All tabs of the window as a session (GH-109).
      SessionsView(_sessions),
      // The search of the server (GH77-AC36). Enter starts it.
      form(
        classes: 'search',
        attributes: {'data-test': 'search-form'},
        events: {
          'submit': (event) {
            event.preventDefault();
            component.controller.search(_query);
          },
        },
        [
          input<String>(
            type: InputType.search,
            attributes: {
              'data-test': 'search',
              'placeholder': 'Search your links',
              'aria-label': 'Search your links',
            },
            onInput: (value) => _query = value,
          ),
        ],
      ),
      if (state.status != null)
        p(
          classes: 'sync',
          attributes: {'data-test': 'sync-status'},
          [
            Component.text(state.status!),
            if (state.syncOff) ...[
              Component.text(' '),
              a(
                href: 'options.html',
                attributes: {'target': '_blank', 'data-action': 'options'},
                [Component.text('Set up sync')],
              ),
            ],
          ],
        ),
      if (state.loading)
        p([Component.text('Loading…')])
      else if (state.rows.isEmpty)
        p(
          attributes: {'data-test': 'empty'},
          [
            Component.text(
              state.query.isEmpty ? 'No links saved yet.' : 'No link matches.',
            ),
          ],
        )
      else ...[
        ul([for (final row in state.rows) _row(row)]),
        if (state.hasMore)
          button(
            classes: 'more',
            attributes: {'data-action': 'more'},
            onClick: component.controller.more,
            [Component.text('More')],
          ),
      ],
    ]);
  }

  Component _row(LinkRow row) {
    final controller = component.controller;
    return li(
      classes: [
        'link',
        if (row.isRead) 'read',
        if (row.waiting) 'waiting',
      ].join(' '),
      attributes: {
        'data-test': 'link-row',
        'data-url': row.url,
        if (row.waiting) 'data-waiting': 'true',
      },
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.label)]),
          span(classes: 'host', [Component.text(row.host)]),
        ]),
        div(classes: 'actions', [
          _button('open', 'Open', () => controller.open(row)),
          // A save that waits is not on the server, so it has no change.
          if (row.waiting)
            span(classes: 'host', [Component.text('Waits for the server')])
          else ...[
            row.isRead
                ? _button(
                    'unread',
                    'Mark unread',
                    () => controller.toggleRead(row),
                  )
                : _button(
                    'read',
                    'Mark read',
                    () => controller.toggleRead(row),
                  ),
            _button('archive', 'Archive', () => controller.archive(row)),
          ],
        ]),
      ],
    );
  }

  Component _button(String action, String label, void Function() onClick) =>
      button(
        attributes: {'data-action': action},
        onClick: onClick,
        [Component.text(label)],
      );
}
