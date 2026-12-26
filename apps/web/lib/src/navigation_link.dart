import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import 'app_controller.dart';
import 'browser_navigation.dart';

/// One link set for both wide presentations and the narrow modal drawer.
/// Browser shortcuts, opening a new tab and copying addresses stay native.
Component navigationLink(
  AppController controller,
  String id,
  String address,
  List<Component> children, {
  String? classes,
  Map<String, String>? attributes,
}) => a(
  id: id,
  href: controller.href(address),
  classes: classes,
  attributes: attributes,
  events: {
    'click': (event) {
      final click = event as web.MouseEvent;
      if (click.metaKey ||
          click.ctrlKey ||
          click.altKey ||
          click.shiftKey ||
          click.button != 0) {
        return;
      }
      event.preventDefault();
      focusElement(id);
      controller.visit(address);
    },
  },
  children,
);
