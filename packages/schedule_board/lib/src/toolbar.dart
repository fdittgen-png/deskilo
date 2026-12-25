// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'controller.dart';
import 'first_that_fits.dart';
import 'look.dart';
import 'words.dart';

/// How a line of controls says what it holds, from the widest to the narrowest.
enum ToolbarRoom {
  /// Every control with its name.
  names,

  /// The choices side by side, the rest as signs.
  signs,

  /// One menu for the choices, one for the rest.
  menus,
}

/// Something the rows of a board can stand for: its name for [BoardController.rows], what people call it, and its sign.
typedef BoardRowsChoice = ({String id, String label, IconData sign});

/// A form, and what its rows stand for where there is a choice.
typedef _Look = ({BoardForm form, BoardRowsChoice? rows});

/// Where a board looks, on one line: the days, the way to others, how long a time and in which form, and whatever the host
/// adds at the end. The line says as much as it has room for; undo and redo, which every board has on its keys and in its
/// notice, stand there where there is room left.
class BoardToolbar<T> extends StatelessWidget {
  const BoardToolbar({
    required this.controller,
    this.editing,
    this.periods = BoardPeriod.values,
    this.forms = BoardForm.values,
    this.rows = const [],
    this.trailing,
    super.key,
  });

  final BoardController controller;
  final BoardEditing<T>? editing;

  /// The choices this business offers its people; one alone is no choice and is not shown.
  final List<BoardPeriod> periods;
  final List<BoardForm> forms;

  /// What the rows of [BoardForm.resources] can stand for; each stands among the forms as one of its own.
  final List<BoardRowsChoice> rows;

  /// The host's own controls, for the room they have.
  final List<Widget> Function(ToolbarRoom room)? trailing;

  /// The room the days keep, in the reader's size of text: a line must not change its form from one week to the next
  /// because the name of a month is longer.
  static const double _daysWidth = 200;

  List<_Look> get _looks => [
    for (final form in forms)
      if (form == BoardForm.resources && rows.isNotEmpty)
        for (final choice in rows) (form: form, rows: choice)
      else
        (form: form, rows: null),
  ];

  _Look? get _look => _looks
      .where((look) => look.form == controller.form && (look.rows == null || look.rows!.id == controller.rows))
      .firstOrNull;

  void _show(_Look look) => controller.show(look.form, rows: look.rows?.id);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, editing]),
    builder: (context, _) => FirstThatFits(
      children: [
        if (editing != null) _line(context, ToolbarRoom.names, undo: true),
        for (final room in ToolbarRoom.values) _line(context, room),
      ],
    ),
  );

  Widget _line(BuildContext context, ToolbarRoom room, {bool undo = false}) {
    final words = BoardScope.wordsOf(context), session = editing?.session, wide = room != ToolbarRoom.menus;
    // a week that stands for every week has no today, and the whole of it is all there is
    final repeats = controller.repeats, steps = !repeats || controller.period != BoardPeriod.week;
    final here = repeats || controller.range.contains(BoardScope.todayOf(context));
    void today() => controller.goTo(BoardScope.todayOf(context));
    return Row(
      children: [
        if (wide && !repeats) ...[
          OutlinedButton(onPressed: here ? null : today, child: Text(words.today)),
          const SizedBox(width: 8),
        ],
        if (steps) ...[
          IconButton(
            tooltip: words.earlier,
            onPressed: () => controller.step(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: words.later,
            onPressed: () => controller.step(1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
        Expanded(
          child: steps
              ? SizedBox(
                  width: BoardLook.grown(context, _daysWidth),
                  child: Align(alignment: AlignmentDirectional.centerStart, child: _days(context, words)),
                )
              : const SizedBox.shrink(),
        ),
        if (!wide && !here) IconButton(tooltip: words.today, onPressed: today, icon: const Icon(Icons.today_rounded)),
        if (session != null && undo) ...[
          IconButton(
            tooltip: words.undo,
            onPressed: session.undoes == null ? null : session.undo,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: words.redo,
            onPressed: session.canRedo ? session.redo : null,
            icon: const Icon(Icons.redo_rounded),
          ),
          const SizedBox(width: 8),
        ],
        if (wide) ..._choices(words) else _menu(words),
        ...?trailing?.call(room),
      ],
    );
  }

  /// The days shown; a tap picks others from a month. A name with too little room stands on two lines, in smaller letters
  /// only where that is not enough, and is never cut.
  Widget _days(BuildContext context, BoardWords words) {
    final month = controller.period == BoardPeriod.month, styles = Theme.of(context).textTheme;
    final style = styles.titleMedium;
    final name = month ? words.month(controller.anchor) : words.range(controller.range);
    final days = FirstThatFits(
      children: [
        Text(name, style: style),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            name.replaceFirst('– ', '–\n'),
            style: style?.copyWith(fontSize: styles.titleSmall?.fontSize, height: styles.titleSmall?.height),
          ),
        ),
      ],
    );
    const room = EdgeInsets.symmetric(horizontal: 12, vertical: 4);
    return controller.repeats
        ? Padding(padding: room, child: days)
        : TextButton(
            style: TextButton.styleFrom(padding: room),
            onPressed: () => _pick(context),
            child: days,
          );
  }

  List<Widget> _choices(BoardWords words) => [
    if (periods.length > 1)
      SegmentedButton<BoardPeriod>(
        showSelectedIcon: false,
        segments: [for (final period in periods) ButtonSegment(value: period, label: Text(words.period(period)))],
        selected: {controller.period},
        onSelectionChanged: (chosen) => controller.period = chosen.single,
      ),
    if (_looks.length > 1) ...[
      const SizedBox(width: 8),
      SegmentedButton<_Look>(
        showSelectedIcon: false,
        emptySelectionAllowed: true,
        segments: [
          for (final look in _looks)
            ButtonSegment(
              value: look,
              icon: Icon(_sign(look), semanticLabel: _name(words, look)),
              tooltip: _name(words, look),
            ),
        ],
        selected: {?_look},
        onSelectionChanged: (chosen) => chosen.isEmpty ? null : _show(chosen.single),
      ),
    ],
  ];

  Widget _menu(BoardWords words) => MenuAnchor(
    menuChildren: [
      if (periods.length > 1)
        for (final period in periods)
          _MenuChoice(
            name: words.period(period),
            holds: period == controller.period,
            first: period == periods.first,
            onChosen: () => controller.period = period,
          ),
      if (periods.length > 1 && _looks.length > 1) const Divider(height: 1),
      if (_looks.length > 1)
        for (final look in _looks)
          _MenuChoice(
            name: _name(words, look),
            holds: look == _look,
            first: periods.length < 2 && look == _looks.first,
            onChosen: () => _show(look),
          ),
    ],
    builder: (context, menu, _) => IconButton(
      tooltip: words.view,
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      icon: Icon(_sign(_look ?? (form: controller.form, rows: null))),
    ),
  );

  static String _name(BoardWords words, _Look look) => look.rows?.label ?? words.form(look.form);

  static IconData _sign(_Look look) => switch (look.form) {
    BoardForm.times => Icons.calendar_view_week_rounded,
    BoardForm.resources => look.rows?.sign ?? Icons.view_timeline_outlined,
    BoardForm.list => Icons.view_agenda_outlined,
  };

  Future<void> _pick(BuildContext context) async {
    final anchor = controller.anchor;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(anchor.year, anchor.month, anchor.dayOfMonth),
      firstDate: DateTime(anchor.year - 10),
      lastDate: DateTime(anchor.year + 10, 12, 31),
    );
    if (picked != null) controller.goTo(Day.fromDate(picked));
  }
}

/// One of the choices of the menu a narrow line has for them. The first takes the focus: the arrows walk the menu from there,
/// and Esc closes it.
class _MenuChoice extends StatelessWidget {
  const _MenuChoice({required this.name, required this.holds, required this.first, required this.onChosen});

  final String name;
  final bool holds;
  final bool first;
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      checked: holds,
      child: MenuItemButton(
        autofocus: first,
        leadingIcon: Icon(holds ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded),
        onPressed: onChosen,
        child: Text(name),
      ),
    ),
  );
}
