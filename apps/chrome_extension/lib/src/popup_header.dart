import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'popup_controller.dart';

/// The first line of the popup: the account, "Options", and "Sign out"
/// (GH110-AC11).
class PopupHeader extends StatelessComponent {
  const PopupHeader(this.controller, {super.key});

  final PopupController controller;

  @override
  Component build(BuildContext context) {
    final text = controller.accountText;
    return header([
      span(
        classes: 'account',
        attributes: {'data-test': 'account', 'title': ?text},
        [Component.text(text ?? '')],
      ),
      button(
        attributes: {'data-action': 'open-options'},
        onClick: controller.options,
        [Component.text('Options')],
      ),
      if (controller.account?.signedIn ?? false)
        button(
          attributes: {'data-action': 'sign-out'},
          disabled: controller.signingOut,
          onClick: controller.signOut,
          [Component.text('Sign out')],
        ),
    ]);
  }
}
