import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'navigation_icons.dart';
import 'popup_controller.dart';

/// The search of the server (GH77-AC36). "Search" and Enter both submit
/// the form (GH-103).
class SearchForm extends StatefulComponent {
  const SearchForm(this.controller, {super.key});

  final PopupController controller;

  @override
  State<SearchForm> createState() => _SearchFormState();
}

class _SearchFormState extends State<SearchForm> {
  var _query = '';

  @override
  Component build(BuildContext context) => form(
    classes: 'search',
    attributes: {'data-test': 'search-form', 'role': 'search'},
    events: {
      'submit': (event) {
        event.preventDefault();
        component.controller.search(_query);
      },
    },
    [
      icon('search'),
      input<String>(
        type: InputType.search,
        attributes: {
          'data-test': 'search',
          'placeholder': 'Search your links',
          'aria-label': 'Search your links',
        },
        onInput: (value) {
          _query = value;
          component.controller.typed(value);
        },
      ),
      button(
        type: ButtonType.submit,
        attributes: {'data-action': 'search'},
        [Component.text('Search')],
      ),
    ],
  );
}
