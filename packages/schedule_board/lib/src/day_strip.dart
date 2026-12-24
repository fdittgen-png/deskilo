// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'controller.dart';
import 'finger_wide.dart';
import 'first_that_fits.dart';
import 'look.dart';
import 'words.dart';

/// The days of a week to choose from, a swipe away from the weeks beside it: the head of a phone's day and list.
class DayStrip<T> extends StatefulWidget {
  const DayStrip({required this.board, super.key});

  final Board<T> board;

  @override
  State<DayStrip<T>> createState() => _DayStripState<T>();
}

class _DayStripState<T> extends State<DayStrip<T>> {
  late final _pages = PageController(initialPage: _pageOf(widget.board.controller.anchor));

  BoardController get _board => widget.board.controller;

  /// The first day of a page. A week that stands for every week is the only one.
  Day _first(int page) =>
      _board.repeats ? _board.weeks.first : Day(page * 7).startOfWeek(_board.firstWeekday) + DateTime.daysPerWeek;

  int _pageOf(Day day) => _board.repeats ? 0 : day.startOfWeek(_board.firstWeekday).number ~/ DateTime.daysPerWeek;

  @override
  void didUpdateWidget(DayStrip<T> old) {
    super.didUpdateWidget(old);
    final page = _pageOf(widget.board.controller.anchor);
    if (_pages.hasClients && _pages.page?.round() != page) _pages.jumpToPage(page);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.board.controller, zone = BoardScope.zoneOf(context);
    final busy = {
      for (final item in widget.board.items)
        if (item.status != ItemStatus.cancelled) ...daysOf(item.start, item.end, zone).days,
    };
    final weekdays = widget.board.options.weekdays;
    return SizedBox(
      height: BoardLook.grown(context, 44) + 20,
      child: FingerWide(
        columns: weekdays.length,
        child: PageView.builder(
          controller: _pages,
          itemCount: controller.repeats ? 1 : null,
          onPageChanged: (page) {
            final anchor = controller.anchor;
            if (_pageOf(anchor) != page) controller.goTo(_first(page) + anchor.since(_first(_pageOf(anchor))));
          },
          itemBuilder: (context, page) => Row(
            children: [
              for (final day in DayRange(_first(page), _first(page) + 6).days)
                if (weekdays.contains(day.weekday))
                  Expanded(
                    child: _StripDay(
                      day: day,
                      label: widget.board.dayWords(context, day),
                      chosen: day == controller.anchor,
                      busy: busy.contains(day),
                      open: widget.board.hours.isOpenOn(day),
                      onTap: () => controller.goTo(day),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StripDay extends StatelessWidget {
  const _StripDay({
    required this.day,
    required this.label,
    required this.chosen,
    required this.busy,
    required this.open,
    required this.onTap,
  });

  final Day day;
  final String label;
  final bool chosen;
  final bool busy;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme, words = BoardScope.wordsOf(context);
    final today = day == BoardScope.todayOf(context), number = words.dayNumber(day);
    final ink = chosen
        ? scheme.onPrimary
        : open
        ? scheme.onSurface
        : scheme.onSurfaceVariant;
    Widget mark(String text) => AnimatedContainer(
      duration: BoardLook.motionOf(context),
      constraints: BoxConstraints(minWidth: number.isEmpty ? 40 : 32),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: ShapeDecoration(
        color: chosen ? scheme.primary : null,
        shape: StadiumBorder(side: today ? BorderSide(color: scheme.primary, width: 2) : BorderSide.none),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: theme.textTheme.titleSmall?.copyWith(color: ink),
      ),
    );
    return Semantics(
      button: true,
      selected: chosen,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        // the keyboard goes from day to day on the board
        canRequestFocus: false,
        customBorder: const StadiumBorder(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (number.isNotEmpty) ...[
              Text(
                words.weekday(day, narrow: true),
                style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
            ],
            // a day without a number has nothing but its name
            number.isEmpty
                ? FirstThatFits(children: [mark(words.weekday(day)), mark(words.weekday(day, narrow: true))])
                : mark(number),
            const SizedBox(height: 2),
            SizedBox.square(
              dimension: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(color: busy ? scheme.primary : Colors.transparent, shape: BoxShape.circle),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
