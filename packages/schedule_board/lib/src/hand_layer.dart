// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'item_box.dart';
import 'item_tile.dart';
import 'look.dart';
import 'stage.dart';
import 'stops.dart';
import 'surface.dart';
import 'words.dart';

/// Over the items, and the only thing drawn anew while something moves: where the thing in hand would lie, with its times
/// and, when it cannot stay there, the reason; new items on their way; the free time a click would take; the place of the
/// keyboard; the chosen item and its knobs; and in full the item a mouse rests on.
class HandLayer<T> extends StatelessWidget {
  const HandLayer({required this.stage, super.key});

  final BoardStageState<T> stage;

  @override
  Widget build(BuildContext context) {
    final editing = stage.widget.board.editing;
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge([editing, editing?.carried, stage.hover, stage.place.at]),
        builder: (context, _) => Stack(children: [..._around(context), if (editing != null) ..._held(context)]),
      ),
    );
  }

  List<Widget> _around(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary, hover = stage.hover.value;
    final hand = stage.hand, here = stage.place.here, holding = hand?.isHolding ?? false;
    return [
      if (hover?.free case final free?)
        for (final rect in _rects(free))
          _at(
            rect,
            _outline(
              context,
              color.withValues(alpha: 0.5),
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Icon(Icons.add_rounded, size: 16, color: color),
              ),
            ),
          ),
      for (final piece in stage.chosen) _at(piece.rect, _outline(context, color, width: 2)),
      if (!holding && here != null) _at(here.rect.inflate(1), _keyboardAt(context, here)),
      if (!holding && hand != null)
        for (final rect in stage.chosen.expand<Rect>(_knobsOf))
          _at(
            rect,
            DecoratedBox(
              decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
            ),
          ),
      if (hover case (:final piece?, part: _, free: _, told: true))
        _beside(
          piece.rect,
          _Words(first: piece.item.title, more: stage.widget.board.wordsFor(context, piece.item, titled: false)),
        ),
    ];
  }

  /// Where [piece] is pulled to make it longer or shorter: at those of its ends that are in it.
  Iterable<Rect> _knobsOf(Piece<T> piece) {
    if (!piece.item.can(ItemAct.resize)) return const [];
    final rect = piece.rect, down = stage.along == Axis.vertical;
    Rect knob(Offset at) => Rect.fromCenter(center: at, width: down ? 32 : 6, height: down ? 6 : 32);
    return [
      if (piece.startsHere) knob(down ? rect.topCenter : rect.centerLeft),
      if (piece.endsHere) knob(down ? rect.bottomCenter : rect.centerRight),
    ];
  }

  /// The place of the keyboard. An item and a stretch of free time have words of their own; a day among days is told here.
  Widget _keyboardAt(BuildContext context, Stop<T> here) {
    final ring = _outline(context, Theme.of(context).colorScheme.primary, width: 3), free = here.free;
    return free == null || here.span != null
        ? ring
        : Semantics(
            key: ValueKey(here.key),
            container: true,
            focusable: true,
            focused: true,
            label: stage.widget.onFree == null
                ? freeWords(context, stage.widget.board, free)
                : _dayWords(context, free),
            child: ring,
          );
  }

  /// Where a day is only chosen it may well have its items.
  String _dayWords(BuildContext context, Placement free) {
    final board = stage.widget.board, zone = BoardScope.zoneOf(context), day = zone.wallOf(free.start).day;
    final here = board.items.where((item) => daysOf(item.start, item.end, zone).contains(day));
    return board.dayWords(context, day, count: board.complete ? here.length : null);
  }

  List<Widget> _held(BuildContext context) {
    final session = stage.widget.board.session!, scheme = Theme.of(context).colorScheme;
    final words = BoardScope.wordsOf(context);
    final held = session.inHand, after = held?.after, verdict = session.verdict;
    final rects = after == null ? const <Rect>[] : _rects(after).toList();
    return [
      for (final placement in session.arriving)
        for (final rect in _rects(placement))
          _at(rect, ItemTile(title: '', color: scheme.primary, size: rect.size, faint: true)),
      for (final rect in rects)
        _at(
          rect,
          ItemTile(
            title: held!.item?.title ?? '',
            size: rect.size,
            color: held.item == null ? scheme.primary : BoardLook.of(context).tone(scheme, held.item!.tone),
            along: stage.along,
            lifted: true,
            outline: verdict is Blocks ? scheme.error : scheme.primary,
          ),
        ),
      if (rects.isNotEmpty)
        _beside(
          rects.first,
          _Words(
            first: stage.widget.board.tells?.call(held!) ?? whereWords(context, held!, stage.widget.board.resources),
            sign: switch (verdict) {
              Fits() => null,
              Warns() => Icons.info_outline_rounded,
              Blocks() => Icons.block_rounded,
            },
            more: switch (verdict) {
              Fits() => '',
              Warns(:final issue, words: final said) ||
              Blocks(:final issue, words: final said) => words.issue(issue, said),
            },
          ),
        ),
    ];
  }

  /// The rectangles of [placement], a hair narrower so the lines of the ground stay seen around it.
  Iterable<Rect> _rects(Placement placement) => stage
      .rectsOf(placement)
      .map((r) => Rect.fromLTRB(r.left + 1, r.top + 1, r.right - 2, math.max(r.bottom, r.top + 20) - 1));

  static Widget _at(Rect rect, Widget child) =>
      PositionedDirectional(start: rect.left, top: rect.top, width: rect.width, height: rect.height, child: child);

  static Widget _beside(Rect rect, Widget child) => Positioned.fill(
    child: Builder(
      builder: (context) => CustomSingleChildLayout(delegate: _Beside(rect, Directionality.of(context)), child: child),
    ),
  );

  static Widget _outline(BuildContext context, Color color, {double width = 1, Widget? child}) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BoardLook.of(context).radius),
        side: BorderSide(color: color, width: width),
      ),
    ),
    child: child,
  );
}

/// A few words beside something, read aloud whenever they change.
class _Words extends StatelessWidget {
  const _Words({required this.first, this.more = '', this.sign});

  final String first;
  final String more;
  final IconData? sign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final style = theme.textTheme.labelMedium?.copyWith(color: scheme.onInverseSurface);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: scheme.inverseSurface,
        elevation: 4,
        borderRadius: BorderRadius.circular(BoardLook.of(context).radius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(first, style: style?.copyWith(fontWeight: FontWeight.w600)),
              if (more.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sign != null) ...[
                      Icon(sign, size: 14, color: scheme.onInverseSurface),
                      const SizedBox(width: 4),
                    ],
                    Flexible(child: Text(more, style: style)),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Under [held] when there is room, else over it, and never beyond the board.
class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.held, this.direction);

  final Rect held;
  final TextDirection direction;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: math.min(280, constraints.maxWidth));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final start = math.max(0.0, math.min(held.left, size.width - childSize.width));
    final below = held.bottom + 6;
    return Offset(
      direction == TextDirection.rtl ? size.width - start - childSize.width : start,
      below + childSize.height <= size.height ? below : math.max(0, held.top - 6 - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_Beside old) => old.held != held || old.direction != direction;
}
