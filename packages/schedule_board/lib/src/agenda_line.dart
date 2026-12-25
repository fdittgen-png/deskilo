// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'look.dart';
import 'words.dart';
import 'words_and_button.dart';

/// What is said of an item beside its time and title, part by part: where it is with the first of its details, then the rest.
List<String> partsOf<T>(Board<T> board, BoardItem<T> item) {
  final [first, ...rest] = item.detail.split('\n');
  return [
    [board.noteOf(item), first].where((part) => part.isNotEmpty).join(', '),
    ...rest,
  ].where((part) => part.isNotEmpty).toList();
}

/// One item as a line: when, what and who, its state, and the one button most people come for. With [columns] its parts stand
/// side by side, each under that of the line above; without, one under the other.
class AgendaLine<T> extends StatelessWidget {
  const AgendaLine({
    required this.board,
    required this.item,
    required this.day,
    required this.hours,
    this.columns,
    super.key,
  });

  final Board<T> board;
  final BoardItem<T> item;
  final Day day;

  /// The width of the hours before it, the same for every line of a list: see [hoursIn].
  final double hours;

  /// How many parts the longest of the lines has, where there is room for them beside each other.
  final int? columns;

  static const double _roomForColumns = 720;

  /// The width kept for the button in a line of columns, whatever its word: the parts beside it stay in line.
  static const double _button = 208;

  /// The width an hour takes on one line, in the words of the reader's clock, and never less than a word of "all day" needs:
  /// none is cut in two.
  static double hoursIn(BuildContext context) {
    final words = BoardScope.wordsOf(context), text = Theme.of(context).textTheme;
    return [
      for (final hour in const [10, 22]) BoardLook.widthOf(context, text.titleSmall, [words.time(hour * 60)]),
      BoardLook.widthOf(context, text.bodySmall, words.allDay.split(' ')),
    ].fold(BoardLook.grown(context, 48), math.max);
  }

  /// Whether lines of [width] have the room for columns, at the size of text in use.
  static bool sideBySide(BuildContext context, double width) => width >= BoardLook.grown(context, _roomForColumns);

  @override
  Widget build(BuildContext context) {
    final action = board.action?.call(context, item), open = board.onOpen;
    final line = Semantics(
      // a line of its own also where it is the only one under its day
      container: true,
      button: open != null,
      label: board.wordsFor(context, item),
      excludeSemantics: true,
      onTap: open == null ? null : () => open(item),
      child: LineInk(onTap: open == null ? null : () => open(item), child: _line(context)),
    );
    if (columns == null) {
      return InkLine(
        child: WordsAndButton(
          words: line,
          button: action == null ? null : Padding(padding: const EdgeInsetsDirectional.only(end: 16), child: action),
        ),
      );
    }
    return InkLine(
      child: Row(
        children: [
          Expanded(child: line),
          if (board.action != null)
            SizedBox(
              width: BoardLook.grown(context, _button),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(padding: const EdgeInsetsDirectional.only(end: 16), child: action),
              ),
            ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context) {
    final words = BoardScope.wordsOf(context), theme = Theme.of(context), scheme = theme.colorScheme;
    final span = item.placement.allDay ? null : minutesOn(day, item.start, item.end, BoardScope.zoneOf(context));
    final quiet = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final parts = [for (final part in partsOf(board, item)) Text(part, style: quiet)];
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: hours,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: span == null
                    ? [Text(words.allDay, style: quiet)]
                    : [
                        Text(words.time(span.from), style: theme.textTheme.titleSmall),
                        if (span.to > span.from) Text(words.time(span.to), style: quiet),
                      ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 4,
              height: 36,
              decoration: ShapeDecoration(
                color: BoardLook.of(context).tone(scheme, item.tone),
                shape: const StadiumBorder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_title(theme), if (columns == null) ...parts, ?_state(context, scheme, quiet)],
              ),
            ),
            if (columns case final columns?)
              for (var i = 0; i < columns; i++) ...[
                const SizedBox(width: 16),
                Expanded(flex: 2, child: i < parts.length ? parts[i] : const SizedBox.shrink()),
              ],
          ],
        ),
      ),
    );
  }

  Widget _title(ThemeData theme) {
    final title = Text(
      item.title,
      style: theme.textTheme.bodyLarge?.copyWith(
        decoration: item.status == ItemStatus.cancelled ? TextDecoration.lineThrough : null,
      ),
    );
    final sign = item.status == ItemStatus.confirmed ? board.sign?.call(item) : null;
    if (sign == null) return title;
    return Row(
      spacing: 4,
      children: [
        Icon(sign, size: 18, color: theme.colorScheme.primary),
        Flexible(child: title),
      ],
    );
  }

  Widget? _state(BuildContext context, ColorScheme scheme, TextStyle? quiet) {
    final icon = switch (item.status) {
      ItemStatus.confirmed => null,
      ItemStatus.waiting => Icons.hourglass_top_rounded,
      ItemStatus.cancelled => Icons.block_rounded,
    };
    if (icon == null) return null;
    return Row(
      spacing: 4,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        Flexible(child: Text(board.standingOf(context, item), style: quiet)),
      ],
    );
  }
}
