import 'package:jaspr/jaspr.dart';
import 'package:jaspr/dom.dart';

import 'popup_controller.dart';

/// The popup, rendered from [PopupController.state].
class PopupView extends StatefulComponent {
  const PopupView(this.controller, {super.key});

  final PopupController controller;

  @override
  State<PopupView> createState() => _PopupViewState();
}

class _PopupViewState extends State<PopupView> {
  @override
  void initState() {
    super.initState();
    component.controller.onChange = () => setState(() {});
    component.controller.start();
  }

  @override
  Component build(BuildContext context) {
    final state = component.controller.state;
    return div(classes: 'popup', [
      h1([Component.text('Atode')]),
      if (state.notice != null)
        p(
          classes: 'notice',
          attributes: {'data-test': 'notice'},
          [Component.text(state.notice!)],
        ),
      if (state.syncStatus != null)
        p(
          classes: 'sync',
          attributes: {'data-test': 'sync-status'},
          [
            Component.text(state.syncStatus!),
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
          [Component.text('No links saved yet.')],
        )
      else
        ul([for (final row in state.rows) _row(row)]),
    ]);
  }

  Component _row(LinkRow row) {
    final controller = component.controller;
    return li(
      classes: row.isRead ? 'link read' : 'link',
      attributes: {'data-test': 'link-row', 'data-url': row.url},
      [
        div(classes: 'text', [
          span(classes: 'label', [Component.text(row.label)]),
          span(classes: 'host', [Component.text(row.host)]),
        ]),
        div(classes: 'actions', [
          _button('open', 'Open', () => controller.open(row)),
          row.isRead
              ? _button(
                  'unread',
                  'Mark unread',
                  () => controller.toggleRead(row),
                )
              : _button('read', 'Mark read', () => controller.toggleRead(row)),
          _button('archive', 'Archive', () => controller.archive(row)),
          _button('delete', 'Delete', () => controller.delete(row)),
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
