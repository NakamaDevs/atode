import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'action_button.dart';
import 'navigation_icons.dart';
import 'popup_controller.dart';
import 'session_service.dart';

/// The view Saved links of the popup, rendered from
/// [PopupController.state].
class LinksView extends StatelessComponent {
  const LinksView(this.controller, {super.key});

  final PopupController controller;

  @override
  Component build(BuildContext context) {
    final state = controller.state;
    return Component.fragment([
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
        p(classes: 'sync', [Component.text('Loading…')])
      else if (state.rows.isEmpty)
        p(
          classes: 'sync',
          attributes: {'data-test': 'empty'},
          [
            Component.text(
              state.query.isEmpty ? 'No links saved yet.' : 'No link matches.',
            ),
          ],
        )
      else ...[
        ul(classes: 'stories', [for (final row in state.rows) _row(row)]),
        if (state.hasMore)
          actionButton(
            'more',
            [Component.text('More')],
            controller.more,
            classes: 'more',
          ),
      ],
    ]);
  }

  Component _row(LinkRow row) {
    final sessions = [
      for (final tag in row.linkState.link.tags)
        if (tag.startsWith(sessionPrefix)) tag.substring(sessionPrefix.length),
    ];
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
        siteMark(row.host),
        div(classes: 'story-copy', [
          a(
            href: row.url,
            classes: 'story-title',
            attributes: {'data-action': 'open', 'title': row.label},
            events: {
              'click': (event) {
                event.preventDefault();
                controller.open(row);
              },
            },
            [Component.text(row.label)],
          ),
          div(classes: 'meta', [
            span(classes: 'site', [Component.text(row.host)]),
            // A save that waits is not on the server, so it has no state.
            if (row.waiting)
              span([Component.text('Waits for the server')])
            else
              span(classes: 'reading ${row.isRead ? 'read' : 'unread'}', [
                if (row.isRead) icon('check') else span(classes: 'dot', []),
                Component.text(row.isRead ? 'Read' : 'Unread'),
              ]),
          ]),
          if (sessions.isNotEmpty)
            div(
              classes: 'membership',
              attributes: {'title': sessions.join(', ')},
              [
                icon('sessions'),
                span([Component.text(sessions.first)]),
                if (sessions.length > 1)
                  Component.text('+${sessions.length - 1}'),
              ],
            ),
        ]),
        // A save that waits has no change either (GH77-AC41).
        if (!row.waiting)
          div(classes: 'row-actions', [
            row.isRead
                ? _action('unread', 'Mark unread', 'unread', row)
                : _action('read', 'Mark read', 'check', row),
            _action('archive', 'Archive', 'archive', row),
          ]),
      ],
    );
  }

  Component _action(String action, String label, String glyph, LinkRow row) =>
      actionButton(
        action,
        [icon(glyph)],
        () => action == 'archive'
            ? controller.archive(row)
            : controller.toggleRead(row),
        classes: 'icon-button',
        attributes: {'aria-label': label, 'title': label},
      );
}
