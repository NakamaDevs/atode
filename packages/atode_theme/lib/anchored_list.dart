import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A list of rows with one height that keeps its place when its rows
/// change (GH-108).
///
/// [changes] tells the list that [move] can be new. When the number of the
/// move is new, the list puts the row `index` at the top, with `pixel`
/// pixels of it above the edge, in the same frame as the new rows.
class AnchoredList extends StatefulWidget {
  const AnchoredList({
    super.key,
    required this.changes,
    required this.move,
    required this.length,
    required this.prototype,
    required this.itemBuilder,
    required this.onVisible,
    required this.onScrolling,
    required this.onSettled,
    this.extraRows = 0,
    this.physics,
  });

  /// How long after the last scroll [onSettled] runs.
  static const settleTime = Duration(milliseconds: 500);

  final Listenable changes;
  final ({int number, int index, double pixel}) Function() move;

  /// The number of rows now, without [extraRows].
  final int Function() length;

  /// The rows after the last link, such as "Show more".
  final int extraRows;

  /// Each row gets the height of this one.
  final Widget prototype;
  final IndexedWidgetBuilder itemBuilder;

  /// The first and the last visible row, and the pixels of the first one
  /// above the top edge.
  final void Function(int first, int last, double pixel) onVisible;
  final ValueChanged<bool> onScrolling;

  /// The place is stable, or the list goes away after a scroll.
  final VoidCallback onSettled;
  final ScrollPhysics? physics;

  @override
  State<AnchoredList> createState() => _AnchoredListState();
}

class _AnchoredListState extends State<AnchoredList> {
  final _controller = ScrollController();
  final _prototype = GlobalKey();
  Timer? _settle;

  /// The height of a row, from the last layout.
  double? _extent;

  /// The number of the last move that the list did.
  int? _done;

  /// The place of the list in rows, to keep it when the height changes.
  double _rows = 0;

  /// [_rows] when [AnchoredList.onSettled] last ran.
  double _settledRows = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_scrolled);
    widget.changes.addListener(_changed);
    // The height of a row is known after the first layout.
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstMove());
  }

  @override
  void didUpdateWidget(AnchoredList old) {
    super.didUpdateWidget(old);
    if (old.changes != widget.changes) {
      old.changes.removeListener(_changed);
      widget.changes.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.changes.removeListener(_changed);
    widget.onScrolling(false);
    if (_settle?.isActive ?? false) {
      _settle!.cancel();
      _settled();
    }
    _controller.dispose();
    super.dispose();
  }

  void _firstMove() {
    if (!mounted || _done != null) return;
    setState(_goToMove);
    _settle?.cancel();
    _settledRows = _rows;
  }

  void _changed() {
    if (_done != null && widget.move().number != _done) _goToMove();
  }

  void _goToMove() {
    final move = widget.move();
    _done = move.number;
    final top = move.index == 0 && move.pixel <= 0;
    _goTo(top ? 0 : move.index * (_extent ?? 0) + move.pixel);
  }

  void _goTo(double offset) {
    final extent = _extent;
    if (extent == null || !_controller.hasClients) return;
    final position = _controller.position;
    final end =
        (widget.length() + widget.extraRows) * extent -
        position.viewportDimension;
    final target = offset.clamp(0.0, max(0.0, end)).toDouble();
    if (target != position.pixels) {
      if (target <= position.maxScrollExtent) {
        position.jumpTo(target);
      } else {
        // The rows that make the list long enough come in the next frame.
        // A jump now would spring back.
        position.correctBy(target - position.pixels);
        // correctBy tells nobody, so the viewport must get its layout here.
        final row = _prototype.currentContext?.findRenderObject();
        RenderAbstractViewport.maybeOf(row)?.markNeedsLayout();
      }
    }
    _report();
  }

  /// Runs in the layout, so it only notes the height.
  void _measured(double height) {
    final old = _extent;
    _extent = height;
    if (old == null || old == height || _done == null) return;
    // The text size of the system changed: the same row stays at the top.
    final rows = _rows;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _goTo(rows * height);
    });
  }

  void _scrolled() {
    if (_done == null) return;
    _report();
    _settle?.cancel();
    _settle = Timer(AnchoredList.settleTime, _settled);
  }

  void _settled() {
    _settledRows = _rows;
    widget.onSettled();
  }

  void _report() {
    final extent = _extent;
    if (extent == null || extent <= 0 || !_controller.hasClients) return;
    final position = _controller.position;
    final length = widget.length();
    if (length == 0) return;
    final pixels = position.pixels;
    _rows = max(0, pixels / extent);
    final first = (pixels / extent).floor().clamp(0, length - 1);
    final last = ((pixels + position.viewportDimension) / extent).floor();
    widget.onVisible(
      first,
      last.clamp(first, length - 1),
      pixels - first * extent,
    );
  }

  bool _noted(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) widget.onScrolling(true);
    if (notification is ScrollEndNotification) {
      widget.onScrolling(false);
      // A pull at the top comes back to the same place.
      if (_rows == _settledRows) _settle?.cancel();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final move = widget.move();
    return Opacity(
      // The first layout is at the top, before the list goes to its place.
      opacity: _done == null && (move.index > 0 || move.pixel > 0) ? 0 : 1,
      child: NotificationListener<ScrollNotification>(
        onNotification: _noted,
        child: ListView.builder(
          controller: _controller,
          physics: widget.physics,
          padding: EdgeInsets.zero,
          prototypeItem: _Measured(
            key: _prototype,
            onHeight: _measured,
            child: widget.prototype,
          ),
          itemCount: widget.length() + widget.extraRows,
          itemBuilder: widget.itemBuilder,
        ),
      ),
    );
  }
}

/// Tells the height of its child at each layout.
class _Measured extends SingleChildRenderObjectWidget {
  const _Measured({
    required super.key,
    required this.onHeight,
    required super.child,
  });

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured renderObject) =>
      renderObject.onHeight = onHeight;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;

  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }
}
