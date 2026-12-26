import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'extension_identity.dart';
import 'links_view.dart';
import 'popup_controller.dart';
import 'popup_header.dart';
import 'save_page_button.dart';
import 'save_tabs_form.dart';
import 'search_form.dart';
import 'sessions_controller.dart';
import 'sessions_view.dart';

/// The popup, rendered from [PopupController.state].
///
/// The save actions and the search stay above the view that the
/// destinations select (GH134-AC1).
class PopupView extends StatefulComponent {
  const PopupView(
    this.controller, {
    required this.identity,
    this.onFocus,
    super.key,
  });

  final PopupController controller;
  final ExtensionIdentity identity;

  /// Moves the focus to the control with this action name.
  final void Function(String action)? onFocus;

  @override
  State<PopupView> createState() => _PopupViewState();
}

class _PopupViewState extends State<PopupView> {
  late final _sessions = SessionsController(
    component.controller.backend,
    onSaved: component.controller.refresh,
    listShown: () => component.controller.page == PopupPage.sessions,
  );

  @override
  void initState() {
    super.initState();
    _sessions.onChange = () => setState(() {});
    component.controller
      ..onChange = (() => setState(() {}))
      ..onSignedOut = () {
        _sessions.clear();
        // "Sign out" goes away with the account (GH134-AC4).
        component.onFocus?.call('links');
      };
    // A server rendering ends before an answer could come.
    if (kIsWeb) component.controller.start();
  }

  @override
  Component build(BuildContext context) {
    final controller = component.controller;
    final state = controller.state;
    final page = controller.page;
    final count = switch (page) {
      PopupPage.links => state.count,
      PopupPage.sessions =>
        _sessions.listComplete ? _sessions.state.sessions?.length : null,
    };
    return div(classes: 'popup', [
      PopupHeader(controller, _sessions, identity: component.identity),
      main_([
        SavePageButton(controller),
        if (state.notice != null)
          p(
            classes: 'notice',
            attributes: {'data-test': 'notice', 'role': 'status'},
            [Component.text(state.notice!)],
          ),
        SaveTabsForm(_sessions),
        SearchForm(controller),
        div(classes: 'headline', [
          h2([Component.text(page.label)]),
          if (count != null) span(classes: 'count', [Component.text('$count')]),
        ]),
        switch (page) {
          PopupPage.links => LinksView(controller),
          PopupPage.sessions => SessionsView(_sessions),
        },
      ]),
    ]);
  }
}
