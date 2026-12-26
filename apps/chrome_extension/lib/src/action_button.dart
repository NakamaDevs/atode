import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// A button of the popup with the action name [action].
///
/// While it [waits], it has `aria-disabled` and not `disabled`, because
/// Chrome takes the focus away from a disabled control (GH134-AC4). Each
/// controller ignores a second click itself.
Component actionButton(
  String action,
  List<Component> children,
  void Function() onClick, {
  bool waits = false,
  String? classes,
  Map<String, String> attributes = const {},
}) => button(
  type: ButtonType.button,
  classes: classes,
  attributes: {
    'data-action': action,
    if (waits) 'aria-disabled': 'true',
    ...attributes,
  },
  onClick: onClick,
  children,
);
