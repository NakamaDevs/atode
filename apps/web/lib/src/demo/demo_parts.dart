/// The banner and the demo-only controls of the demo (GH-147). They fill
/// the [DemoParts] slot of the real views.
library;

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../app_controller.dart';
import '../app_view.dart';
import '../browser_navigation.dart';
import 'demo_store.dart';

DemoParts demoParts(AppController app, DemoAccountApi api) => (
  banner: _banner(app, api),
  saveForm: _SaveForm(app, api),
  rowActions: (row, index) => _rowActions(app, api, row, index),
);

Component _banner(AppController app, DemoAccountApi api) => aside(
  classes: 'demo-banner',
  attributes: {'data-test': 'demo-banner', 'aria-label': 'About this demo'},
  [
    p([
      strong([Component.text('This is a demo.')]),
      Component.text(
        ' The links and their pages are made up. Your changes stay in this '
        'browser. In Atode, you save, read and archive links with the '
        'extension and the apps.',
      ),
    ]),
    button(
      type: ButtonType.button,
      disabled: app.busy,
      attributes: {'data-action': 'demo-reset'},
      onClick: () => app.change(
        api.reset,
        done: () => 'The demo shows the sample data again.',
      ),
      [Component.text('Reset demo')],
    ),
  ],
);

Component _rowActions(
  AppController app,
  DemoAccountApi api,
  LinkRow row,
  int index,
) {
  Component action(String name, String text, void Function() write) {
    final id = 'demo-$name-$index';
    return button(
      id: id,
      type: ButtonType.button,
      disabled: app.busy,
      attributes: {
        'data-action': 'demo-$name',
        'aria-label': '$text: ${row.title}',
      },
      onClick: () async {
        await app.change(write);
        // The row can leave a filtered list. Then the heading gets the focus.
        afterPaint(() => focusElement(id));
      },
      [Component.text(text)],
    );
  }

  final archived = row.state == 'archived';
  final read = row.state == 'read';
  return div(classes: 'demo-actions', [
    if (!archived)
      action(
        'read',
        read ? 'Mark unread' : 'Mark read',
        () => api.setRead(row.key, !read),
      ),
    action(
      'archive',
      archived ? 'Unarchive' : 'Archive',
      () => api.setArchived(row.key, !archived),
    ),
  ]);
}

class _SaveForm extends StatefulComponent {
  const _SaveForm(this.app, this.api);

  final AppController app;
  final DemoAccountApi api;

  @override
  State<_SaveForm> createState() => _SaveFormState();
}

class _SaveFormState extends State<_SaveForm> {
  String _url = '';
  String _title = '';

  /// A new number gives a new, empty form.
  int _saves = 0;

  Future<void> _save() async {
    bool? added;
    await component.app.change(
      () => added = component.api.save(_url, title: _title),
      done: () => added!
          ? 'Saved in this browser.'
          : 'This address is in the demo already.',
    );
    if (added == null) return;
    setState(() {
      _url = _title = '';
      _saves++;
    });
    afterPaint(() => focusElement('demo-url'));
  }

  @override
  Component build(BuildContext context) {
    Component field(
      String id,
      String text,
      String placeholder,
      void Function(String value) onInput,
    ) => div(classes: 'field', [
      label(htmlFor: id, [Component.text(text)]),
      input<String>(
        id: id,
        type: InputType.text,
        attributes: {'autocomplete': 'off', 'placeholder': placeholder},
        onInput: onInput,
      ),
    ]);
    return form(
      key: ValueKey(_saves),
      classes: 'demo-save',
      attributes: {'data-test': 'demo-save'},
      events: {
        'submit': (event) {
          event.preventDefault();
          _save();
        },
      },
      [
        field(
          'demo-url',
          'Address',
          'https://garden.example/',
          (value) => _url = value,
        ),
        field(
          'demo-title',
          'Title (optional)',
          'A page to read later',
          (value) => _title = value,
        ),
        button(
          type: ButtonType.submit,
          disabled: component.app.busy,
          attributes: {'data-action': 'demo-save'},
          [Component.text('Save link')],
        ),
      ],
    );
  }
}
