import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'navigation_icons.dart';
import 'tab_options.dart';

/// The "Tabs" part of the options page (GH-109), rendered from
/// [TabOptionsController.state].
class TabOptionsView extends StatefulComponent {
  const TabOptionsView(this.controller, {super.key});

  final TabOptionsController controller;

  @override
  State<TabOptionsView> createState() => _TabOptionsViewState();
}

class _TabOptionsViewState extends State<TabOptionsView> {
  @override
  void initState() {
    super.initState();
    component.controller.onChange = () => setState(() {});
    // Only a browser has the worker that answers. A server rendering ends
    // before an answer could come.
    if (kIsWeb) component.controller.start();
  }

  @override
  Component build(BuildContext context) {
    final controller = component.controller;
    final state = controller.state;
    return section(classes: 'tab-options', [
      sectionTitle('Tabs', 'tabs'),
      if (state != null) ...[
        _check(
          'click-saves-all',
          'A click on the Atode button saves all tabs of the window',
          state.clickSavesAll,
          (on) => (
            clickSavesAll: on,
            keepTabs: state.keepTabs,
            closePinned: state.closePinned,
          ),
        ),
        _check(
          'keep-tabs',
          'Keep the tabs open after "Save all tabs"',
          state.keepTabs,
          (on) => (
            clickSavesAll: state.clickSavesAll,
            keepTabs: on,
            closePinned: state.closePinned,
          ),
        ),
        _check(
          'close-pinned',
          'Also close pinned tabs after "Save all tabs"',
          state.closePinned,
          (on) => (
            clickSavesAll: state.clickSavesAll,
            keepTabs: state.keepTabs,
            closePinned: on,
          ),
          disabled: state.keepTabs,
        ),
      ],
      if (controller.notice != null)
        p(classes: 'notice', [Component.text(controller.notice!)]),
      p(classes: 'hint', [
        Component.text(
          'Right-click the Atode button to save one tab, to save all tabs, or '
          'to open Atode. To see or change the keyboard shortcuts, open '
          'chrome://extensions/shortcuts.',
        ),
      ]),
    ]);
  }

  Component _check(
    String name,
    String text,
    bool on,
    TabOptions Function(bool on) change, {
    bool disabled = false,
  }) => label(classes: 'check', [
    input<bool>(
      type: InputType.checkbox,
      checked: on,
      disabled: disabled,
      attributes: {'data-test': name},
      onChange: (_) => component.controller.set(change(!on)),
    ),
    Component.text(' $text'),
  ]);
}
