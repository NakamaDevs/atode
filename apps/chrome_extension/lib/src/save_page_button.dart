import 'package:jaspr/jaspr.dart';

import 'action_button.dart';
import 'navigation_icons.dart';
import 'popup_controller.dart';

/// "Save this page" of the popup (GH-101). The popup saves the page only
/// after a click here. With no tab to save, it shows nothing.
class SavePageButton extends StatelessComponent {
  const SavePageButton(this.controller, {super.key});

  final PopupController controller;

  @override
  Component build(BuildContext context) => controller.canSave
      ? actionButton(
          'save-page',
          [icon('links'), Component.text('Save this page')],
          controller.savePage,
          waits: controller.saving,
          classes: 'primary save-page',
        )
      : Component.empty();
}
