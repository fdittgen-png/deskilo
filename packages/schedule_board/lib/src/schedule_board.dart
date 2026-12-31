// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'agenda.dart';
import 'board.dart';
import 'controller.dart';
import 'day_strip.dart';
import 'look.dart';
import 'month_grid.dart';
import 'notice.dart';
import 'resource_grid.dart';
import 'time_grid.dart';
import 'words.dart';

/// Everything that has a time, on one board: the days and the form its [controller] names, drawn for the width it is given.
///
/// ```dart
/// ScheduleBoard<Booking>(
///   controller: controller,
///   items: [for (final b in bookings) toItem(b)],
///   resources: rooms,
///   hours: openHours,
///   editing: editing, // leave out for a board that is only read
///   onOpen: (item) => showBooking(item.data),
/// )
/// ```
class ScheduleBoard<T> extends StatefulWidget {
  const ScheduleBoard({
    required this.controller,
    required this.items,
    this.complete = true,
    this.resources = const [],
    this.options = const BoardOptions(),
    this.hours,
    this.resourceHours = const {},
    this.editing,
    this.onOpen,
    this.action,
    this.sign,
    super.key,
  });

  final BoardController controller;
  final List<BoardItem<T>> items;

  /// Whether [items] are all there is on the days shown. While they are still being read, or could not be, the days and
  /// their hours stand and nothing is called empty; the host says how its read stands.
  final bool complete;
  final List<BoardResource> resources;
  final BoardOptions options;

  /// When the business is open; null for always.
  final OpenHours? hours;
  final Map<String, OpenHours> resourceHours;
  final BoardEditing<T>? editing;
  final void Function(BoardItem<T> item)? onOpen;
  final Widget? Function(BuildContext context, BoardItem<T> item)? action;
  final IconData? Function(BoardItem<T> item)? sign;

  @override
  State<ScheduleBoard<T>> createState() => _ScheduleBoardState<T>();
}

class _ScheduleBoardState<T> extends State<ScheduleBoard<T>> {
  /// Under this width a board is a phone's: a strip of days above it, a month of dots with the day's list below.
  // content-fit: seven columns of a week side by side, each with its name
  static const double _narrow = 600;

  /// The width a place needs to stand as a column beside others instead of as a row.
  static const double _placeColumn = 160;

  /// Around the view, to know whether the keyboard is on it when another takes its place.
  final _keyboard = FocusNode(debugLabel: 'view of a board', canRequestFocus: false, skipTraversal: true);

  /// Whether the person's last step was a key, on this board or beside it.
  bool _byKeys = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _keyboard.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent _) {
    _byKeys = true;
    return false;
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _byKeys = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tellFacts();
  }

  @override
  void didUpdateWidget(ScheduleBoard<T> old) {
    super.didUpdateWidget(old);
    _tellFacts();
    widget.editing?.session.settle(widget.items);
  }

  void _tellFacts() {
    final zone = BoardScope.zoneOf(context);
    widget.editing?.session.facts = () => BoardFacts(
      items: widget.items,
      hours: widget.hours ?? OpenHours.always,
      resourceHours: widget.resourceHours,
      zone: zone,
      now: BoardScope.nowOf(context),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: boardKeys(context, widget.controller, widget.editing?.session),
    child: FocusTraversalGroup(
      child: ListenableBuilder(
        listenable: Listenable.merge([widget.controller, widget.editing]),
        builder: (context, _) => Column(
          children: [
            Expanded(child: LayoutBuilder(builder: _build)),
            if (widget.editing case final editing?)
              BoardNotice<T>(
                editing: editing,
                tells: (change) =>
                    BoardScope.wordsOf(context).told(change.kind, whereWords(context, change, widget.resources)),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _build(BuildContext context, BoxConstraints room) {
    final controller = widget.controller, session = widget.editing?.session, options = widget.options;
    final items = session == null ? widget.items : session.shown(widget.items);
    final placements = [for (final item in items) item.placement];
    final board = Board<T>(
      controller: controller,
      items: items,
      complete: widget.complete,
      resources: widget.resources,
      options: options.copyWith(
        weekdays: weekdaysFor(controller.weeks, placements, options, BoardScope.zoneOf(context)),
      ),
      hours: widget.hours ?? OpenHours.always,
      resourceHours: widget.resourceHours,
      editing: widget.editing,
      onOpen: widget.onOpen,
      action: widget.action,
      sign: widget.sign,
      turn: controller.step,
      hasKeyboard: _keyboard.hasFocus,
      byKeys: _byKeys,
    );
    final narrow = room.maxWidth < _narrow;
    final view = KeyedSubtree(
      key: ValueKey((controller.range, controller.form)),
      child: _view(context, board, room.maxWidth, narrow: narrow),
    );
    final alone = controller.range.length == 1 && controller.form != BoardForm.list;
    final why = alone ? board.hours.closures[controller.anchor] : null;
    return Column(
      children: [
        if (narrow && controller.period == BoardPeriod.day) DayStrip<T>(board: board),
        // of several days each says it itself
        if (why != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              BoardScope.wordsOf(context).closedOn(why),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        Expanded(
          child: GestureDetector(
            supportedDevices: const {PointerDeviceKind.touch},
            onHorizontalDragEnd: (details) {
              final speed = details.primaryVelocity ?? 0;
              if (speed.abs() < 300) return;
              controller.step((speed < 0) == (Directionality.of(context) == TextDirection.ltr) ? 1 : -1);
            },
            child: Focus(
              focusNode: _keyboard,
              includeSemantics: false,
              child: AnimatedSwitcher(duration: BoardLook.motionOf(context), child: view),
            ),
          ),
        ),
      ],
    );
  }

  Widget _view(BuildContext context, Board<T> board, double width, {required bool narrow}) {
    final controller = widget.controller, range = controller.range;
    final days = [
      for (final day in range.days)
        if (range.length == 1 || board.options.weekdays.contains(day.weekday)) day,
    ];
    switch ((controller.form, controller.period)) {
      case (BoardForm.list, _):
        return _KeyboardOnList(
          takesOver: board.hasKeyboard,
          child: Agenda<T>(board: board, days: range),
        );
      case (BoardForm.times, BoardPeriod.month) when narrow:
        return Column(
          children: [
            SizedBox(
              height: MonthGrid.heightOf(context, controller.anchor, controller.firstWeekday),
              child: MonthGrid<T>(board: board),
            ),
            Expanded(
              child: Agenda<T>(board: board, days: DayRange.single(controller.anchor)),
            ),
          ],
        );
      case (BoardForm.times, BoardPeriod.month):
        return MonthGrid<T>(board: board);
      case (BoardForm.resources, _) when widget.resources.isNotEmpty || !widget.complete:
        // few places stand side by side as columns, many as rows
        final places = widget.resources.length;
        final columns = days.length == 1 && places > 0 && width / places >= _placeColumn;
        return columns
            ? TimeGrid<T>(board: board, cells: [for (final r in widget.resources) (day: days.single, resourceId: r.id)])
            : ResourceGrid<T>(board: board, days: days);
      case _:
        return TimeGrid<T>(board: board, cells: [for (final day in days) (day: day, resourceId: null)]);
    }
  }
}

/// A list has no one stop for all of it. Where the keyboard was on the view before, the list as a whole has it: the keys of
/// the board go on working, and Tab leads to the first line.
class _KeyboardOnList extends StatefulWidget {
  const _KeyboardOnList({required this.takesOver, required this.child});

  final bool takesOver;
  final Widget child;

  @override
  State<_KeyboardOnList> createState() => _KeyboardOnListState();
}

class _KeyboardOnListState extends State<_KeyboardOnList> {
  final _focus = FocusNode(debugLabel: 'list of a board', skipTraversal: true);

  @override
  void initState() {
    super.initState();
    if (widget.takesOver) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus.requestFocus() : null);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(focusNode: _focus, includeSemantics: false, child: widget.child);
}

/// The keys of a board, for a host that lists them beside its own: T today, D W M the period, A the list, PageUp and
/// PageDown earlier and later, Ctrl+Z and Ctrl+Y undo and redo. They work while the focus is on the board.
Map<ShortcutActivator, VoidCallback> boardKeys<T>(
  BuildContext context,
  BoardController controller,
  EditSession<T>? session,
) => {
  const SingleActivator(LogicalKeyboardKey.keyT): () => controller.goTo(BoardScope.todayOf(context)),
  const SingleActivator(LogicalKeyboardKey.keyD): () => controller.period = BoardPeriod.day,
  const SingleActivator(LogicalKeyboardKey.keyW): () => controller.period = BoardPeriod.week,
  const SingleActivator(LogicalKeyboardKey.keyM): () => controller.period = BoardPeriod.month,
  const SingleActivator(LogicalKeyboardKey.keyA): () =>
      controller.form = controller.form == BoardForm.list ? BoardForm.times : BoardForm.list,
  const SingleActivator(LogicalKeyboardKey.pageUp): () => controller.step(-1),
  const SingleActivator(LogicalKeyboardKey.pageDown): () => controller.step(1),
  ...editKeys(session),
};

/// Undo and redo, with Ctrl and with Command.
Map<ShortcutActivator, VoidCallback> editKeys<T>(EditSession<T>? session) => {
  if (session != null)
    for (final command in const [true, false]) ...{
      SingleActivator(LogicalKeyboardKey.keyZ, control: command, meta: !command): session.undo,
      SingleActivator(LogicalKeyboardKey.keyY, control: command, meta: !command): session.redo,
      SingleActivator(LogicalKeyboardKey.keyZ, control: command, meta: !command, shift: true): session.redo,
    },
};
