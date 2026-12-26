import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'action_button.dart';
import 'extension_identity.dart';
import 'navigation_icons.dart';
import 'page_heading.dart';
import 'popup_controller.dart';
import 'sessions_controller.dart';

/// The top of the popup: the account and "Sign out" (GH110-AC11), and then
/// the three destinations (GH134-AC1).
class PopupHeader extends StatelessComponent {
  const PopupHeader(
    this.controller,
    this.sessions, {
    required this.identity,
    super.key,
  });

  final PopupController controller;
  final SessionsController sessions;
  final ExtensionIdentity identity;

  @override
  Component build(BuildContext context) {
    final text = controller.accountText;
    return header([
      div(classes: 'first-line', [
        brandMark(),
        PageHeading('Atode', identity),
        span(
          classes: 'account',
          attributes: {'data-test': 'account', 'title': ?text},
          [Component.text(text ?? '')],
        ),
        actionButton(
          'open-atode',
          [icon('up')],
          sessions.openWeb,
          waits: sessions.state.busy,
          classes: 'icon-button',
          attributes: {'aria-label': 'Open Atode', 'title': 'Open Atode'},
        ),
        if (controller.account?.signedIn ?? false)
          actionButton(
            'sign-out',
            [Component.text('Sign out')],
            controller.signOut,
            waits: controller.signingOut,
            classes: 'quiet',
          ),
      ]),
      nav(
        classes: 'destinations',
        attributes: {'aria-label': 'Main'},
        [
          _destination('links', PopupPage.links),
          _destination('sessions', PopupPage.sessions),
          actionButton('open-options', [
            icon('settings'),
            Component.text('Settings'),
          ], controller.options),
        ],
      ),
    ]);
  }

  Component _destination(String action, PopupPage page) =>
      actionButton(action, [icon(page.name), Component.text(page.label)], () {
        controller.show(page);
        if (page == PopupPage.sessions) sessions.load();
      }, attributes: {if (page == controller.page) 'aria-current': 'page'});
}
