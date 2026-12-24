// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'item_tile.dart';
import 'look.dart';
import 'stage.dart';
import 'surface.dart';
import 'words.dart';

/// One item where it lies: its tile, and what a screen reader says of it and can do with it.
class ItemBox<T> extends StatelessWidget {
  const ItemBox({required this.stage, required this.piece, required this.faint, super.key});

  final BoardStageState<T> stage;
  final Piece<T> piece;
  final bool faint;

  @override
  Widget build(BuildContext context) {
    final item = piece.item, board = stage.widget.board, hand = stage.hand;
    final words = BoardScope.wordsOf(context), open = board.onOpen;
    return _StopWords<T>(
      stage: stage,
      stop: item.id,
      rect: piece.rect,
      button: open != null,
      chosen: board.controller.selected == item.id,
      label: board.wordsFor(context, item),
      onTap: open == null ? null : () => open(item),
      customSemanticsActions: {
        if (hand != null) ...{
          if (item.can(ItemAct.move)) ...{
            CustomSemanticsAction(label: words.moveEarlier): () => hand.step(item, -1),
            CustomSemanticsAction(label: words.moveLater): () => hand.step(item, 1),
          },
          if (item.can(ItemAct.resize)) ...{
            CustomSemanticsAction(label: words.makeLonger): () => hand.step(item, 1, endOnly: true),
            CustomSemanticsAction(label: words.makeShorter): () => hand.step(item, -1, endOnly: true),
          },
          if (item.can(ItemAct.remove)) CustomSemanticsAction(label: words.remove): () => hand.session.remove(item),
        },
      },
      child: ExcludeSemantics(child: stage.widget.tile?.call(context, piece, faint: faint) ?? _tile(context, words)),
    );
  }

  Widget _tile(BuildContext context, BoardWords words) {
    final item = piece.item, span = wallTimes(item.placement, BoardScope.zoneOf(context));
    final starts = item.placement.allDay ? '' : words.time(span.from);
    return ItemTile(
      title: item.title,
      size: piece.rect.size,
      // among days the hour it begins is enough; among hours both, where they fit
      times: item.placement.allDay || stage.widget.surface.hours == null ? starts : words.times(span),
      starts: starts,
      detail: item.detail,
      status: item.status,
      sign: stage.widget.board.sign?.call(item),
      color: BoardLook.of(context).tone(Theme.of(context).colorScheme, item.tone),
      along: stage.along,
      lasts: !item.placement.isMoment,
      startsHere: piece.startsHere,
      endsHere: piece.endsHere,
      faint: faint,
    );
  }
}

/// Free time for a screen reader: what others see as an empty place is named, and can be taken.
class FreeBox<T> extends StatelessWidget {
  const FreeBox({required this.stage, required this.rect, required this.span, required this.first, super.key});

  final BoardStageState<T> stage;
  final Rect rect;
  final Placement span;

  /// The item it begins with.
  final Placement first;

  @override
  Widget build(BuildContext context) => PositionedDirectional(
    start: rect.left,
    top: rect.top,
    width: rect.width,
    height: rect.height,
    child: _StopWords<T>(
      stage: stage,
      stop: first,
      rect: rect,
      button: true,
      label: freeWords(context, stage.widget.board, span),
      onTap: () {
        final session = stage.hand?.session;
        if (session?.begin(first) ?? false) session!.commit();
      },
      child: const SizedBox.expand(),
    ),
  );
}

/// What a screen reader says of free time: when, and in which row.
String freeWords<T>(BuildContext context, Board<T> board, Placement free) => [
  BoardScope.wordsOf(context).free,
  placementWords(context, free),
  ?board.resource(free.resourceId)?.title,
].join(', ');

/// The words of a stop of the keyboard. Where the keyboard is, a screen reader is too, and the other way round.
class _StopWords<T> extends StatelessWidget {
  const _StopWords({
    required this.stage,
    required this.stop,
    required this.rect,
    required this.label,
    required this.button,
    required this.child,
    this.chosen = false,
    this.onTap,
    this.customSemanticsActions,
  });

  final BoardStageState<T> stage;

  /// What the stage calls it, and where it lies.
  final Object stop;
  final Rect rect;
  final String label;
  final bool button;
  final bool chosen;
  final VoidCallback? onTap;
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: stage.place.at,
    builder: (context, _, child) => Semantics(
      container: true,
      button: button,
      selected: chosen ? true : null,
      label: label,
      focusable: true,
      focused: stage.place.isAt(stop, rect),
      onFocus: () => stage.goHere(stop, rect),
      onTap: onTap,
      customSemanticsActions: customSemanticsActions,
      child: child,
    ),
    child: child,
  );
}
