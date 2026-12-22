import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'popup_controller.dart';

/// "Save this page" of the popup (GH-101). The popup saves the page only
/// after a click here. With no tab to save, it shows nothing.
class SavePageButton extends StatelessComponent {
  const SavePageButton(this.controller, {super.key});

  final PopupController controller;

  @override
  Component build(BuildContext context) => controller.canSave
      ? button(
          classes: 'primary save-page',
          attributes: {'data-action': 'save-page'},
          disabled: controller.saving,
          onClick: controller.savePage,
          [Component.text('Save this page')],
        )
      : Component.empty();
}
