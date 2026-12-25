// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'agenda_line.dart';
import 'board.dart';
import 'look.dart';
import 'words.dart';

/// The items day by day, one line each: the form for a phone, for a long period and for whoever would rather read. It opens
/// at today, with the days before above it. A day closed for a reason stands here too, whatever is on it. Days without
/// anything lead on to the next one that has something.
class Agenda<T> extends StatelessWidget {
  const Agenda({required this.board, required this.days, super.key});

  final Board<T> board;
  final DayRange days;

  static const _today = ValueKey('today');

  /// The longest a line gets: an eye still finds its way from the words to the button at its end.
  static const double _longest = 1120;

  @override
  Widget build(BuildContext context) {
    final today = BoardScope.todayOf(context), byDay = _byDay(BoardScope.zoneOf(context));
    if (byDay.isEmpty) return board.complete ? _Nothing<T>(board: board, after: days.last) : const SizedBox.expand();
    final shown = byDay.keys.toList()..sort((a, b) => a.since(b));
    final past = [
      for (final day in shown.reversed)
        if (day < today) day,
    ];
    final next = [
      for (final day in shown)
        if (day >= today) day,
    ];
    final parts = [
      0,
      for (final items in byDay.values)
        for (final item in items) partsOf(board, item).length,
    ].reduce(math.max);
    return LayoutBuilder(
      builder: (context, room) {
        final columns = AgendaLine.sideBySide(context, room.maxWidth) ? parts : null;
        final hours = AgendaLine.hoursIn(context);
        Widget section(List<Day> days, {Key? key}) => SliverPadding(
          key: key,
          padding: EdgeInsetsDirectional.only(end: math.max(0, room.maxWidth - BoardLook.grown(context, _longest))),
          sliver: SliverList.builder(
            itemCount: days.length,
            itemBuilder: (context, i) =>
                _AgendaDay<T>(board: board, day: days[i], items: byDay[days[i]]!, hours: hours, columns: columns),
          ),
        );
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          center: past.isEmpty || next.isEmpty ? null : _today,
          slivers: past.isNotEmpty && next.isNotEmpty ? [section(past), section(next, key: _today)] : [section(shown)],
        );
      },
    );
  }

  /// What stands on each day that has something to say, by its hours; the reason a day is closed for is something too.
  Map<Day, List<BoardItem<T>>> _byDay(BoardZone zone) {
    final byDay = <Day, List<BoardItem<T>>>{
      for (final day in board.hours.closures.keys)
        if (days.contains(day)) day: [],
    };
    for (final item in board.items) {
      for (final day in daysOf(item.start, item.end, zone).days) {
        if (days.contains(day)) (byDay[day] ??= []).add(item);
      }
    }
    for (final items in byDay.values) {
      items.sort((a, b) => a.start.compareTo(b.start));
    }
    return byDay;
  }
}

/// Days on which nothing stands, and the way to the next that has something.
class _Nothing<T> extends StatelessWidget {
  const _Nothing({required this.board, required this.after});

  final Board<T> board;
  final Day after;

  @override
  Widget build(BuildContext context) {
    final words = BoardScope.wordsOf(context), zone = BoardScope.zoneOf(context);
    final next = [
      for (final item in board.items)
        if (item.status != ItemStatus.cancelled)
          if (zone.wallOf(item.start).day case final day when day > after) day,
    ]..sort((a, b) => a.since(b));
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          spacing: 8,
          children: [
            Text(words.nothing, textAlign: TextAlign.center),
            if (next.firstOrNull case final day?)
              TextButton(
                onPressed: () => board.controller.goTo(day),
                child: Text(words.nextOn(day), textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    );
  }
}

class _AgendaDay<T> extends StatelessWidget {
  const _AgendaDay({
    required this.board,
    required this.day,
    required this.items,
    required this.hours,
    required this.columns,
  });

  final Board<T> board;
  final Day day;
  final List<BoardItem<T>> items;
  final double hours;
  final int? columns;

  @override
  Widget build(BuildContext context) {
    final words = BoardScope.wordsOf(context), theme = Theme.of(context), why = board.hours.closures[day];
    final today = day == BoardScope.todayOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text.rich(
              TextSpan(
                text: today ? '${words.today}, ${words.day(day)}' : words.day(day),
                style: theme.textTheme.titleSmall?.copyWith(color: today ? theme.colorScheme.primary : null),
                children: [
                  if (why != null)
                    TextSpan(
                      text: '   ${words.closedOn(why)}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
        ),
        for (final item in items)
          AgendaLine<T>(key: ValueKey(item.id), board: board, item: item, day: day, hours: hours, columns: columns),
      ],
    );
  }
}
