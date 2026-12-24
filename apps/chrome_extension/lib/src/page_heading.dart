import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'extension_identity.dart';

/// The heading of a page, with "Dev" next to it in a local build
/// (GH131-AC6).
class PageHeading extends StatelessComponent {
  const PageHeading(this.text, this.identity, {super.key});

  final String text;
  final ExtensionIdentity identity;

  @override
  Component build(BuildContext context) => h1([
    Component.text(text),
    if (identity.isDev) ...[
      Component.text(' '),
      span(
        classes: 'dev',
        attributes: {'data-test': 'dev'},
        [Component.text('Dev')],
      ),
    ],
  ]);
}
