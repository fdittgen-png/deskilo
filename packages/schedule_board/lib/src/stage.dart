// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'gestures.dart';
import 'hand.dart';
import 'hand_layer.dart';
import 'item_box.dart';
import 'keyboard_place.dart';
import 'look.dart';
import 'stops.dart';
import 'surface.dart';
import 'words.dart';

/// What is under the mouse: a piece and which part of it, or free time. [told] once it rested there for a moment.
typedef Under<T> = ({Piece<T>? piece, ItemPart part, Placement? free, bool told});

/// The ground of a view, as large as its [surface], with its [pieces] on it. There is one hand, one focus and one cursor
/// for the whole of it: the stage knows where everything lies, so an item is no more than a drawing with a label, and a
/// board of hundreds is as light in the hand as one of ten.
///
/// One Tab stop: inside, the arrows go to the next item or free time. Enter opens an item or takes free time, Space picks
/// an item up and lets it go, the arrows then carry it, with Shift only its end; Escape puts it back, Delete removes it.
class BoardStage<T> extends StatefulWidget {
  const BoardStage({
    required this.board,
    required this.surface,
    required this.pieces,
    this.window,
    this.rectsOf,
    this.onFree,
    this.offersFree = true,
    this.ground,
    this.over,
    this.tile,
    super.key,
  });

  final Board<T> board;
  final BoardSurface surface;
  final List<Piece<T>> pieces;

  /// The part to build; null for all of it.
  final Rect? window;

  /// Where this view draws what is in hand, when not as its surface has it: nowhere, when the view beside it does.
  final List<Rect> Function(Placement placement)? rectsOf;

  /// What a tap on free time does instead of taking it.
  final void Function(Spot spot)? onFree;

  /// Whether new items are made here.
  final bool offersFree;

  /// Under and over the items.
  final Widget? ground;
  final Widget? over;

  /// Draws a piece in another way than as a tile.
  final Widget Function(BuildContext context, Piece<T> piece, {required bool faint})? tile;

  @override
  State<BoardStage<T>> createState() => BoardStageState<T>();
}

class BoardStageState<T> extends State<BoardStage<T>> implements PointerTarget {
  static final _arrows = {
    LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
    LogicalKeyboardKey.arrowRight: TraversalDirection.right,
    LogicalKeyboardKey.arrowUp: TraversalDirection.up,
    LogicalKeyboardKey.arrowDown: TraversalDirection.down,
  };

  /// Null on a board this person does not change.
  BoardHand<T>? hand;
  final hover = ValueNotifier<Under<T>?>(null);

  late final place = KeyboardPlace<T>(() => _stops);
  final _focus = FocusNode(debugLabel: 'board');

  /// Whether the keyboard comes without looking for its place: a pointer or a screen reader brings it.
  bool _placed = false;
  Timer? _resting;
  List<Stop<T>> _free = const [];
  List<EdgeDraggingAutoScroller> _scrollers = const [];
  Offset _at = Offset.zero;

  Axis get along => widget.surface.hours?.axis ?? Axis.horizontal;

  bool get _offersFree => hand != null && widget.offersFree && widget.board.options.creates;

  List<Rect> rectsOf(Placement placement) =>
      widget.rectsOf?.call(placement) ?? widget.surface.rectsOf(placement, BoardScope.zoneOf(context));
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  @override
  void initState() {
    super.initState();
    if (widget.board.hasKeyboard) {
      _placed = !widget.board.byKeys;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus.requestFocus() : null);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fit();
    _scrollers = [
      for (final axis in Axis.values)
        if (Scrollable.maybeOf(context, axis: axis) case final scrollable?)
          EdgeDraggingAutoScroller(scrollable, velocityScalar: 24, onScrollViewScrolled: () => _carryTo(_at)),
    ];
  }

  @override
  void didUpdateWidget(BoardStage<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _fit();
    place.follow();
  }

  void _fit() {
    final board = widget.board, math = PlacementMath(BoardScope.zoneOf(context), board.options);
    final session = board.options.editable ? board.session : null;
    if (session == null) {
      hand = null;
    } else if (hand?.session != session) {
      hand = BoardHand(session: session, math: math, surface: widget.surface);
    }
    hand
      ?..math = math
      ..surface = widget.surface;
    _free = widget.onFree != null || _offersFree
        ? freeStops(board, widget.surface, math, now: BoardScope.nowOf(context), everyCell: widget.onFree != null)
        : const [];
  }

  @override
  void dispose() {
    _stopScrolling();
    _resting?.cancel();
    _focus.dispose();
    hover.dispose();
    place.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------------------------- where things are

  /// [global] on the surface, counted from its start corner.
  Offset toSurface(Offset global) {
    final local = (context.findRenderObject()! as RenderBox).globalToLocal(global);
    return _rtl ? Offset(widget.surface.size.width - local.dx, local.dy) : local;
  }

  /// The piece at [point], the topmost first.
  Piece<T>? _pieceAt(Offset point) => widget.pieces.where((piece) => piece.rect.contains(point)).lastOrNull;

  /// Which part of [piece] is at [point]: within [reach] of an end that can be pulled, that end.
  ItemPart _partAt(Piece<T> piece, Offset point, {double reach = 6}) {
    final (:item, :rect, :startsHere, :endsHere) = piece;
    if (hand == null || !item.can(ItemAct.resize)) return ItemPart.whole;
    // among days only what lasts days has an end to pull, and a moment has none anywhere
    if (item.placement.isMoment || widget.surface.hours == null && !standsAbove(item.placement)) return ItemPart.whole;
    final (at, from, to) = along == Axis.vertical
        ? (point.dy, rect.top, rect.bottom)
        : (point.dx, rect.left, rect.right);
    if (endsHere && (to - at).abs() <= reach) return ItemPart.end;
    return startsHere && (at - from).abs() <= reach && to - from > 3 * reach ? ItemPart.start : ItemPart.whole;
  }

  /// The end of the chosen item a finger is on: its knobs reach further than they show.
  ({Piece<T> piece, ItemPart part})? _knobAt(Offset point) {
    for (final piece in chosen) {
      if (!piece.rect.inflate(24).contains(point)) continue;
      final part = _partAt(piece, point, reach: math.min(24, piece.rect.shortestSide / 2));
      if (part != ItemPart.whole) return (piece: piece, part: part);
    }
    return null;
  }

  /// The pieces of the item a finger chose last, or whose details the host shows beside the board.
  Iterable<Piece<T>> get chosen {
    final id = widget.board.controller.selected;
    return id == null ? const [] : widget.pieces.where((piece) => piece.item.id == id);
  }

  List<Stop<T>> get _stops => [
    for (final piece in widget.pieces) (rect: piece.rect, item: piece.item, free: null, span: null),
    ..._free,
  ];

  /// A screen reader went to the stop called [key] at [rect]: the keyboard goes there too.
  void goHere(Object key, Rect rect) {
    place.goTo(key, rect);
    _placed = !_focus.hasFocus;
    _focus.requestFocus();
  }

  // ------------------------------------------------------------------------------------------------- mouse and finger

  @override
  void take(Offset at, {bool pressed = false}) {
    if (pressed) widget.board.controller.selected = _pieceAt(toSurface(at))?.item.id;
    _hold(at);
  }

  @override
  bool isKnob(Offset at) => _knobAt(toSurface(at)) != null;

  @override
  void takeKnob(Offset at) {
    if (_knobAt(toSurface(at)) case (:final piece, :final part)?) _hold(at, piece: piece, part: part);
  }

  void _hold(Offset global, {Piece<T>? piece, ItemPart? part}) {
    final point = toSurface(global);
    final over = piece ?? _pieceAt(point);
    if (over == null && !_offersFree) return;
    if (over != null && over.item.acts.isEmpty) return;
    hover.value = null;
    place.pointed(over?.rect ?? point & const Size.square(1), item: over?.item.id);
    hand?.take(point, item: over?.item, part: part ?? (over == null ? ItemPart.whole : _partAt(over, point)));
  }

  @override
  void carry(Offset at) {
    if (!(hand?.isHolding ?? false)) return;
    _at = at;
    _carryTo(at);
    for (final scroller in _scrollers) {
      scroller.startAutoScrollIfNecessary(Rect.fromCenter(center: at, width: 48, height: 48));
    }
  }

  void _carryTo(Offset global) => mounted ? hand?.carry(toSurface(global)) : null;

  @override
  void letGo() {
    _stopScrolling();
    if (_carried case final rect?) place.carried(rect);
    unawaited(hand?.letGo());
  }

  @override
  void putBack() {
    _stopScrolling();
    hand?.putBack();
  }

  /// Where what is in hand lies now.
  Rect? get _carried => switch (hand?.session.inHand?.after) {
    null => null,
    final after => widget.surface.rectsOf(after, BoardScope.zoneOf(context)).firstOrNull,
  };

  void _stopScrolling() {
    for (final scroller in _scrollers) {
      scroller.stopAutoScroll();
    }
  }

  @override
  void tap(Offset at) {
    final point = toSurface(at), piece = _pieceAt(point);
    widget.board.controller.selected = null;
    place.pointed(piece?.rect ?? point & const Size.square(1), item: piece?.item.id);
    if (piece != null) return widget.board.onOpen?.call(piece.item);
    final spot = widget.surface.spotAt(point);
    if (spot == null) return;
    if (widget.onFree case final onFree?) return onFree(spot);
    if (_offersFree) unawaited(hand?.placeAt(spot));
  }

  void _hoverAt(Offset? global) {
    if (global == null || (hand?.isHolding ?? false)) {
      _resting?.cancel();
      hover.value = null;
      return;
    }
    final point = toSurface(global), piece = _pieceAt(point), before = hover.value;
    if (piece != null && piece == before?.piece) {
      hover.value = (piece: piece, part: _partAt(piece, point), free: null, told: before!.told);
      return;
    }
    _resting?.cancel();
    final spot = piece == null && _offersFree && widget.onFree == null ? widget.surface.spotAt(point) : null;
    final under = (
      piece: piece,
      part: piece == null ? ItemPart.whole : _partAt(piece, point),
      free: spot == null ? null : hand!.math.placed(spot),
      told: false,
    );
    hover.value = under;
    if (piece == null) return;
    _resting = Timer(const Duration(milliseconds: 600), () {
      if (hover.value?.piece == piece) hover.value = (piece: piece, part: under.part, free: null, told: true);
    });
  }

  MouseCursor get _cursor => switch (hover.value) {
    (piece: _?, part: ItemPart.start || ItemPart.end, free: _, told: _) =>
      along == Axis.vertical ? SystemMouseCursors.resizeUpDown : SystemMouseCursors.resizeLeftRight,
    (piece: _?, part: _, free: _, told: _) => SystemMouseCursors.click,
    _ => MouseCursor.defer,
  };

  /// Zooms: the wheel with Ctrl or Command, or two fingers on a touchpad.
  void _onSignal(PointerSignalEvent event) {
    final keys = HardwareKeyboard.instance;
    final factor = switch (event) {
      PointerScaleEvent(:final scale) => scale,
      PointerScrollEvent(:final scrollDelta) when keys.isControlPressed || keys.isMetaPressed =>
        scrollDelta.dy < 0 ? 1.1 : 1 / 1.1,
      _ => null,
    };
    if (factor == null) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) => widget.board.controller.zoom *= factor);
  }

  // -------------------------------------------------------------------------------------------------------- keyboard

  void _onFocus(bool focused) {
    if (!focused) {
      if (place.at.value != null) putBack();
      place.leave();
    } else if (!_placed) {
      place.goBack() ? _reveal(place.here!.rect, margin: 0) : _go(place.first(BoardScope.nowOf(context)));
    }
    _placed = false;
  }

  bool _go(Stop<T>? stop) {
    if (stop == null) return false;
    place.goTo(stop.key, stop.rect);
    _reveal(stop.rect);
    return true;
  }

  void _reveal(Rect rect, {double margin = 24}) {
    final width = widget.surface.size.width;
    context.findRenderObject()?.showOnScreen(
      rect: (_rtl ? Rect.fromLTRB(width - rect.right, rect.top, width - rect.left, rect.bottom) : rect).inflate(margin),
      duration: BoardLook.motionOf(context),
      curve: Curves.easeOut,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) =>
      event is! KeyUpEvent && _does(event.logicalKey) ? KeyEventResult.handled : KeyEventResult.ignored;

  bool _does(LogicalKeyboardKey key) {
    final hand = this.hand, holding = hand?.isHolding ?? false;
    if (_arrows[key] case final arrow?) {
      final direction = _rtl ? _mirrored(arrow) : arrow;
      if (!holding) {
        // past the last of them the days before or after come; the keyboard leaves the board by Tab alone
        if (!_go(place.next(direction, now: BoardScope.nowOf(context)))) {
          if (direction == TraversalDirection.left) widget.board.turn?.call(-1);
          if (direction == TraversalDirection.right) widget.board.turn?.call(1);
        }
        return true;
      }
      hand!.nudge(direction, endOnly: HardwareKeyboard.instance.isShiftPressed);
      if (_carried case final rect?) {
        place.carried(rect);
        _reveal(rect);
      }
      return true;
    }
    final here = place.here, item = here?.item, free = here?.free;
    switch (key) {
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.space when holding:
        letGo();
      case LogicalKeyboardKey.escape when holding:
        putBack();
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter when item != null:
        widget.board.onOpen?.call(item);
      case LogicalKeyboardKey.space when item != null && item.acts.isNotEmpty:
        return hand?.session.begin(item.placement, item: item) ?? false;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.space when free != null:
        final spot = widget.surface.spotAt(here!.rect.center);
        if (widget.onFree != null && spot != null) {
          widget.onFree!(spot);
        } else {
          return hand?.session.begin(free) ?? false;
        }
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace when item != null && item.can(ItemAct.remove):
        unawaited(hand?.session.remove(item));
      case LogicalKeyboardKey.keyD when here != null && widget.board.turn != null:
        widget.board.controller.goTo(widget.surface.spotAt(here.rect.topLeft)!.day, period: BoardPeriod.day);
      case _:
        return false;
    }
    return true;
  }

  static TraversalDirection _mirrored(TraversalDirection direction) => switch (direction) {
    TraversalDirection.left => TraversalDirection.right,
    TraversalDirection.right => TraversalDirection.left,
    _ => direction,
  };

  // ------------------------------------------------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final session = widget.board.session;
    return Focus(
      focusNode: _focus,
      // not the board as a whole has the keyboard but the stop it is at, and that one says so
      includeSemantics: false,
      onKeyEvent: _onKey,
      onFocusChange: _onFocus,
      child: Listener(
        onPointerSignal: _onSignal,
        onPointerDown: (_) {
          _placed = !_focus.hasFocus;
          _focus.requestFocus();
          place.at.value = null;
        },
        child: ValueListenableBuilder(
          valueListenable: hover,
          builder: (context, _, child) => MouseRegion(
            cursor: _cursor,
            onHover: (event) => _hoverAt(event.position),
            onExit: (_) => _hoverAt(null),
            child: child,
          ),
          child: BoardGestures(
            target: this,
            carries: hand != null,
            child: Stack(
              children: [
                if (widget.ground case final ground?) Positioned.fill(child: RepaintBoundary(child: ground)),
                for (final stop in _free)
                  if (stop.span case final span?)
                    FreeBox<T>(stage: this, rect: stop.rect, span: span, first: stop.free!),
                for (final piece in widget.pieces)
                  if (window == null || piece.rect.overlaps(window))
                    PositionedDirectional(
                      key: ValueKey((piece.item.id, piece.startsHere)),
                      start: piece.rect.left,
                      top: piece.rect.top,
                      width: piece.rect.width,
                      height: piece.rect.height,
                      child: ItemBox<T>(
                        stage: this,
                        piece: piece,
                        faint:
                            session != null &&
                            (session.inHand?.item?.id == piece.item.id || session.isSaving(piece.item.id)),
                      ),
                    ),
                if (widget.over case final over?) Positioned.fill(child: IgnorePointer(child: over)),
                Positioned.fill(child: HandLayer<T>(stage: this)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
