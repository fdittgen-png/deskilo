// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Where midnight or the first day lies on a body, and how long an hour or a day is: it finds the same time again when the
/// body is drawn closer, or with more hours than before.
typedef FrameScale = ({double zero, double step});

/// Scrolling both ways, with a head that stays on top and a side that stays at the start: the hours of a calendar, the names
/// of a room board, the tasks of a project. Both scroll bars stay in sight. What is far out of sight is not built: [body]
/// and [side] are told the part of the body to fill.
class BoardFrame extends StatefulWidget {
  const BoardFrame({
    required this.size,
    required this.body,
    required this.sideWidth,
    required this.head,
    required this.headHeight,
    this.corner,
    this.side,
    this.start = Offset.zero,
    this.across = _pixels,
    this.down = _pixels,
    super.key,
  });

  static const FrameScale _pixels = (zero: 0, step: 1);

  /// The size of the body.
  final Size size;
  final Widget Function(BuildContext context, Rect window) body;
  final double sideWidth;

  /// As wide as the body.
  final Widget head;
  final double headHeight;

  /// Above the side, beside the head.
  final Widget? corner;

  /// As high as the body.
  final Widget Function(BuildContext context, Rect window)? side;

  /// What the start corner shows until someone scrolls, as far as there is body enough behind it: it goes on being right
  /// when the opening hours or an early item are read later, or another hour comes.
  final Offset start;

  /// How time lies on the body, in the direction it runs in.
  final FrameScale across;
  final FrameScale down;

  @override
  State<BoardFrame> createState() => _BoardFrameState();
}

class _BoardFrameState extends State<BoardFrame> {
  // made by the first build, which knows the view
  late final _across = _startingAt(widget.start.dx, widget.size.width - _view.width);
  late final _down = _startingAt(widget.start.dy, widget.size.height - _view.height);
  final _window = ValueNotifier(Rect.zero);
  Size _view = Size.zero;

  /// Where the frame itself put the view last; it stands elsewhere once someone moved it, and null once someone came closer.
  Offset? _put;

  Offset get _at => Offset(_across.offset, _down.offset);

  ScrollController _startingAt(double wished, double last) =>
      ScrollController(initialScrollOffset: math.max(0, math.min(wished, last)))..addListener(_look);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _put = _at : null);
  }

  @override
  void didUpdateWidget(BoardFrame old) {
    super.didUpdateWidget(old);
    if (!_down.hasClients) return;
    final closer = old.down.step != widget.down.step || old.across.step != widget.across.step;
    final stands = !closer && _at == _put;
    _keepTime(_down, old.down, widget.down, _view.height, widget.size.height);
    _keepTime(_across, old.across, widget.across, _view.width, widget.size.width);
    _put = stands ? _at : null;
    if (stands && widget.start != old.start) WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  /// Closer or farther, the time in the middle stays in the middle; with other hours before it, it stays where it is. Who is
  /// at the beginning stays there.
  void _keepTime(ScrollController scroll, FrameScale before, FrameScale now, double view, double length) {
    if (before == now || scroll.offset <= 0) return;
    final middle = (scroll.offset + view / 2 - before.zero) / before.step;
    scroll.position.correctPixels(math.max(0, math.min(now.zero + middle * now.step - view / 2, length - view)));
  }

  void _begin() {
    if (!mounted || _at != _put) return;
    for (final (scroll, start) in [(_across, widget.start.dx), (_down, widget.start.dy)]) {
      scroll.jumpTo(math.max(0, math.min(start, scroll.position.maxScrollExtent)));
    }
    _put = _at;
  }

  /// The part in sight and as much again on every side; it moves by half a view, so scrolling seldom builds anything.
  void _look() {
    double from(ScrollController scroll, double view) {
      final at = scroll.hasClients ? scroll.offset : scroll.initialScrollOffset;
      return view == 0 ? 0 : (at / (view / 2)).floor() * view / 2 - view;
    }

    _window.value = Offset(from(_across, _view.width), from(_down, _view.height)) & _view * 3.5;
  }

  @override
  void dispose() {
    _across.dispose();
    _down.dispose();
    _window.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      _view = Size(math.max(0, room.maxWidth - widget.sideWidth), math.max(0, room.maxHeight - widget.headHeight));
      _look();
      return _build(context);
    },
  );

  Widget _build(BuildContext context) {
    final side = widget.side;
    // Tab goes from the head to the body also when that is scrolled and so begins above the head
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FocusTraversalOrder(
            order: const NumericFocusOrder(1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(width: widget.sideWidth, child: widget.corner),
                Expanded(
                  child: Flow(
                    delegate: _Along(_across, height: widget.headHeight, direction: Directionality.of(context)),
                    children: [SizedBox(width: widget.size.width, height: widget.headHeight, child: widget.head)],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FocusTraversalOrder(
              order: const NumericFocusOrder(2),
              child: _bars(
                SingleChildScrollView(
                  controller: _down,
                  primary: false,
                  // a host can have it pulled down to read the items again, also where all of them have room
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: widget.size.height,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (side != null) SizedBox(width: widget.sideWidth, child: _windowed(side)),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _across,
                            primary: false,
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(width: widget.size.width, child: _windowed(widget.body)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _windowed(Widget Function(BuildContext, Rect) build) =>
      ValueListenableBuilder(valueListenable: _window, builder: (context, window, _) => build(context, window));

  /// Both scroll bars at the edges of the view: the one across sits in the scroll view down, but is drawn out here.
  Widget _bars(Widget child) => Scrollbar(
    controller: _down,
    child: Scrollbar(
      controller: _across,
      notificationPredicate: (notification) => notification.depth == 1,
      child: ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false), child: child),
    ),
  );
}

/// Lays the head where the body stands. It asks when it paints, after everything is laid out, so the two never drift apart:
/// not at the first frame, and not when a wider window moves the body.
class _Along extends FlowDelegate {
  _Along(this.scroll, {required this.height, required this.direction}) : super(repaint: scroll);

  final ScrollController scroll;
  final double height;
  final TextDirection direction;

  @override
  Size getSize(BoxConstraints constraints) => constraints.constrain(Size(constraints.maxWidth, height));

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final by = scroll.hasClients ? scroll.offset : 0.0;
    final x = direction == TextDirection.rtl ? context.size.width - context.getChildSize(0)!.width + by : -by;
    context.paintChild(0, transform: Matrix4.translationValues(x, 0, 0));
  }

  @override
  bool shouldRelayout(_Along old) => old.height != height;

  @override
  bool shouldRepaint(_Along old) => old.scroll != scroll || old.direction != direction;
}
