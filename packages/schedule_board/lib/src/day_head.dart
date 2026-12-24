// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'first_that_fits.dart';
import 'look.dart';
import 'surface.dart';
import 'words.dart';

/// A day above its column, and the way to it alone: its weekday, as much of it as has room, and its number, today's marked;
/// below them the reason it is closed for.
class DayHead<T> extends StatelessWidget {
  const DayHead({required this.board, required this.day, super.key});

  final Board<T> board;
  final Day day;

  static double heightOf(BuildContext context) => BoardLook.grown(context, 40) + 8;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme, words = BoardScope.wordsOf(context);
    final today = day == BoardScope.todayOf(context),
        number = words.dayNumber(day),
        why = board.whyClosed(context, day);
    void open() => board.controller.goTo(day, period: BoardPeriod.day);
    Widget head(String weekday) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(weekday, style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
        if (number.isNotEmpty)
          Container(
            margin: const EdgeInsetsDirectional.only(start: 6),
            constraints: const BoxConstraints(minWidth: 28),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: today ? ShapeDecoration(color: scheme.primary, shape: const StadiumBorder()) : null,
            child: Text(
              number,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: today ? scheme.onPrimary : scheme.onSurface),
            ),
          ),
      ],
    );
    return Semantics(
      button: true,
      label: board.dayWords(context, day),
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        // the keyboard has a key for it on the board
        canRequestFocus: false,
        child: SizedBox(
          height: heightOf(context),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FirstThatFits(
                children: [
                  // a day without a number has nothing but its name
                  if (number.isEmpty) head(words.day(day)),
                  head(words.weekday(day)),
                  head(words.weekday(day, narrow: true)),
                ],
              ),
              if (why != null)
                Text(
                  why,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A place above its column or beside its row.
class ResourceHead extends StatelessWidget {
  const ResourceHead({required this.resource, this.beside = false, this.onTap, super.key});

  final BoardResource? resource;
  final bool beside;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), detail = resource?.detail ?? '';
    final align = beside ? TextAlign.start : TextAlign.center;
    return Semantics(
      header: true,
      child: InkWell(
        onTap: onTap,
        // the keyboard opens the item in the row
        canRequestFocus: false,
        child: Container(
          height: beside ? null : DayHead.heightOf(context),
          alignment: beside ? AlignmentDirectional.centerStart : Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: beside ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Text(
                resource?.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: align,
                style: theme.textTheme.titleSmall,
              ),
              if (detail.isNotEmpty)
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: align,
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The hours beside a calendar or above a room board; as many as have room.
class HourLabels extends StatelessWidget {
  const HourLabels({required this.hours, super.key});

  final HourAxis hours;

  /// The height of the hours above a room board.
  static double heightOf(BuildContext context) => BoardLook.grown(context, 18) + 8;

  /// The width the longest of the hours of [shown] needs: `9:00 PM` takes more than `21:00`.
  static double widthOf(BuildContext context, MinuteSpan shown) {
    final words = BoardScope.wordsOf(context);
    return BoardLook.widthOf(context, Theme.of(context).textTheme.labelSmall, [
      for (var hour = (shown.from / 60).ceil(); hour * 60 < shown.to; hour++) words.time(hour * 60),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final words = BoardScope.wordsOf(context), theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final down = hours.axis == Axis.vertical;
    final line = heightOf(context) - 8;
    final every = down ? 1 : ((widthOf(context, hours.shown) + 12) / hours.hourExtent).ceil();
    return ExcludeSemantics(
      child: SizedBox(
        width: down ? null : hours.length,
        height: down ? hours.length : heightOf(context),
        child: Stack(
          children: [
            for (var hour = (hours.shown.from / 60).ceil(); hour * 60 < hours.shown.to; hour += every)
              if (hours.offsetOf(hour * 60) case final at)
                PositionedDirectional(
                  // the first one stands inside, the others on their line
                  top: down ? (at < line ? at : at - line / 2) : 4,
                  start: down ? 0 : at + 4,
                  end: down ? 6 : null,
                  child: Text(words.time(hour * 60), style: style, textAlign: TextAlign.end),
                ),
          ],
        ),
      ),
    );
  }
}
