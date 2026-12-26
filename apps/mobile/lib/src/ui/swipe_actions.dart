/// A row that shows action buttons when the person swipes it (GH-85).
library;

import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

/// One button behind a swipe row.
class SwipeAction {
  const SwipeAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  /// Part of the key of the button: `swipe-action-<id>`.
  final String id;

  /// The text under the icon, and the name of the screen-reader action.
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

/// Lets the person swipe [child] to the right to show [startActions] at
/// its left side, or to the left to show [endActions] at its right side.
///
/// A swipe past half of the buttons keeps them open. A tap on [child]
/// while the buttons show closes them and does not reach [child]. A tap
/// on a button closes them and runs the action. A button that shows is a
/// button for a screen reader. Give the same actions to the row as
/// [swipeSemanticsActions], so a screen reader needs no swipe.
///
/// Only one row of a [group] is open at a time.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.child,
    this.startActions = const [],
    this.endActions = const [],
    this.group,
  });

  /// The width of one button.
  static const actionWidth = 76.0;

  /// The part of an open row that stays on the screen, so the person can
  /// tap it or swipe it back. When the buttons need more room, they scroll.
  static const minRowWidth = 48.0;

  final Widget child;
  final List<SwipeAction> startActions;
  final List<SwipeAction> endActions;

  /// The open row of a list, or null. Each row closes when another opens.
  final ValueNotifier<Object?>? group;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController.unbounded(
    vsync: this,
  );

  /// The width of the row at its last layout.
  var _rowWidth = 0.0;

  double get _startWidth => _openWidth(widget.startActions);
  double get _endWidth => _openWidth(widget.endActions);

  double _openWidth(List<SwipeAction> actions) => math.min(
    actions.length * SwipeActions.actionWidth,
    math.max(0, _rowWidth - SwipeActions.minRowWidth),
  );

  bool get _isOpen => _slide.value != 0;

  @override
  void initState() {
    super.initState();
    widget.group?.addListener(_groupChanged);
  }

  @override
  void didUpdateWidget(SwipeActions old) {
    super.didUpdateWidget(old);
    if (old.group != widget.group) {
      old.group?.removeListener(_groupChanged);
      widget.group?.addListener(_groupChanged);
    }
    // The buttons can change while they show: keep the row inside them.
    final value = _slide.value.clamp(-_endWidth, _startWidth);
    if (value != _slide.value) _slide.value = value;
  }

  @override
  void dispose() {
    widget.group?.removeListener(_groupChanged);
    if (widget.group?.value == this) widget.group!.value = null;
    _slide.dispose();
    super.dispose();
  }

  void _groupChanged() {
    if (widget.group!.value != this && _isOpen) _animateTo(0);
  }

  void _animateTo(double target) {
    if (target != 0) {
      widget.group?.value = this;
    } else if (widget.group?.value == this) {
      widget.group!.value = null;
    }
    _slide.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  void _dragged(DragUpdateDetails details) {
    _slide.stop();
    _slide.value = (_slide.value + details.delta.dx).clamp(
      -_endWidth,
      _startWidth,
    );
  }

  void _released(DragEndDetails details) {
    final value = _slide.value;
    final speed = details.primaryVelocity ?? 0;
    // A fast flick opens the side it moves to, or closes an open side.
    if (speed.abs() > 400) {
      if (speed > 0) {
        _animateTo(value < 0 ? 0 : _startWidth);
      } else {
        _animateTo(value > 0 ? 0 : -_endWidth);
      }
      return;
    }
    if (value > 0) {
      _animateTo(value > _startWidth / 2 ? _startWidth : 0);
    } else if (value < 0) {
      _animateTo(-value > _endWidth / 2 ? -_endWidth : 0);
    }
  }

  void _run(SwipeAction action) {
    _animateTo(0);
    action.onPressed();
  }

  Widget _button(SwipeAction action, Color background, Color foreground) =>
      SizedBox(
        width: SwipeActions.actionWidth,
        // A button that shows is a button for a screen reader and for the
        // E2E too.
        child: Semantics(
          button: true,
          label: action.label,
          // The accessibility identifier on iOS, for the E2E.
          identifier: 'swipe-action-${action.id}',
          onTap: () => _run(action),
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('swipe-action-${action.id}'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => _run(action),
            child: ColoredBox(
              color: background,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(action.icon, size: 20, color: foreground),
                    const SizedBox(height: 4),
                    Text(
                      action.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: foreground),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  /// The buttons of one side. They scroll when they do not all fit.
  /// [reverse] keeps the last button at the right edge.
  Widget _buttons(
    List<SwipeAction> actions,
    Color background,
    Color foreground, {
    bool reverse = false,
  }) => NotificationListener<ScrollNotification>(
    // The list and the pull to sync must not read this scroll as theirs.
    onNotification: (_) => true,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: reverse,
      primary: false,
      physics: const ClampingScrollPhysics(),
      child: Row(
        children: [
          for (final action in actions) _button(action, background, foreground),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _rowWidth = constraints.maxWidth;
      return _row(context);
    },
  );

  Widget _row(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, child) {
          // A rotation can make an open row narrower than its buttons.
          final value = _slide.value.clamp(-_endWidth, _startWidth);
          return Stack(
            // The row keeps the full width of the list.
            fit: StackFit.passthrough,
            children: [
              // Only the side that shows is built: the other side must
              // not take a tap.
              if (value > 0)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: value,
                  child: _buttons(
                    widget.startActions,
                    colors.primary,
                    colors.primaryForeground,
                  ),
                ),
              if (value < 0)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: -value,
                  child: _buttons(
                    widget.endActions,
                    colors.secondary,
                    colors.secondaryForeground,
                    reverse: true,
                  ),
                ),
              // It takes a hit only on the row, where it is now: the
              // buttons beside it take their own taps.
              GestureDetector(
                behavior: HitTestBehavior.deferToChild,
                excludeFromSemantics: true,
                onHorizontalDragUpdate: _dragged,
                onHorizontalDragEnd: _released,
                child: Transform.translate(
                  offset: Offset(value, 0),
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      child!,
                      // A tap on an open row only closes it: the tap
                      // does not reach the row.
                      if (value != 0)
                        Positioned.fill(
                          child: GestureDetector(
                            key: const ValueKey('swipe-close'),
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: true,
                            onTap: () => _animateTo(0),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
        child: ColoredBox(color: colors.background, child: widget.child),
      ),
    );
  }
}

/// [actions] as custom actions of a row for a screen reader.
Map<CustomSemanticsAction, VoidCallback> swipeSemanticsActions(
  Iterable<SwipeAction> actions,
) => {
  for (final action in actions)
    CustomSemanticsAction(label: action.label): action.onPressed,
};
