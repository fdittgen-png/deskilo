// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'controller.dart';
import 'surface.dart';
import 'words.dart';

/// The changing of a board: an [EditSession] widgets can listen to. The host keeps it, hands it to the board and shows its
/// own undo with it if it likes. A board without one is read only.
class BoardEditing<T> extends ChangeNotifier {
  BoardEditing({required this.apply, List<BoardRule<T>> rules = const []}) {
    session = EditSession(
      apply: (change) => apply(change),
      // until a board says what stands where, nothing is in the way: no item, no closed hour, no past
      facts: () => BoardFacts(items: const [], hours: OpenHours.always, zone: const UtcZone(), now: DateTime.utc(0)),
      rules: rules,
      onChanged: () => _gone ? null : notifyListeners(),
      onCarried: () => carried.value++,
    );
  }

  /// Counts the steps of what is in hand.
  final carried = ValueNotifier(0);

  /// Carries a change out: asks the person for what is missing, tells the server, and says what became of it.
  final Future<ChangeResult<T>> Function(BoardChange<T> change) apply;

  late final EditSession<T> session;
  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    carried.dispose();
    super.dispose();
  }
}

/// What a host gives a board, handed on to every view as one thing.
@immutable
class Board<T> {
  const Board({
    required this.controller,
    required this.items,
    required this.options,
    required this.hours,
    this.complete = true,
    this.resourceHours = const {},
    this.resources = const [],
    this.editing,
    this.onOpen,
    this.action,
    this.sign,
    this.note,
    this.tells,
    this.turn,
    this.hasKeyboard = false,
    this.byKeys = true,
  });

  final BoardController controller;

  /// The items in sight, those on their way already where they will stand.
  final List<BoardItem<T>> items;

  /// Whether [items] are all that stands on these days; until they are, no day is called empty.
  final bool complete;
  final List<BoardResource> resources;
  final BoardOptions options;
  final OpenHours hours;
  final Map<String, OpenHours> resourceHours;

  /// Null when this person changes nothing here.
  final BoardEditing<T>? editing;
  final void Function(BoardItem<T> item)? onOpen;

  /// A button at the end of an item's line in the list, for the one thing most people come for: book, join, accept.
  final Widget? Function(BuildContext context, BoardItem<T> item)? action;

  /// The host's own sign before the title of an item that stands: who has arrived, what is paid. Its words belong in the
  /// item's detail.
  final IconData? Function(BoardItem<T> item)? sign;

  /// What is said of an item beside its time, where that is not its place.
  final String Function(BoardItem<T> item)? note;

  /// What a change comes to, where that is not a time.
  final String Function(BoardChange<T> change)? tells;

  /// Shows the days before (-1) or after (1), where an arrow finds nothing more on these; null where all days are shown.
  final void Function(int by)? turn;

  /// Whether the keyboard is on the board while it is built: a view that takes the place of another takes it over.
  final bool hasKeyboard;

  /// Whether that view then shows where the keyboard is. After a pointer it does not, and begins where it begins.
  final bool byKeys;

  EditSession<T>? get session => editing?.session;

  OpenHours hoursOf(String? resourceId) => resourceHours[resourceId] ?? hours;

  /// Where a day begins of which nobody says when it does.
  static const int _morning = 8 * 60;

  /// The minute a view of [cells] begins with: a little before now where today is among them, else when the first opens.
  /// Days that never close, or do not open, begin in the morning, or with an item before that.
  int firstMinute(BuildContext context, Iterable<BoardCell> cells) {
    final zone = BoardScope.zoneOf(context), now = zone.wallOf(BoardScope.nowOf(context));
    if (cells.any((cell) => cell.day == now.day)) return now.minute - 45;
    final opens = [for (final cell in cells) ...hoursOf(cell.resourceId).on(cell.day)].map((span) => span.from);
    if (opens.isNotEmpty && !opens.contains(0)) return opens.reduce(math.min);
    final starts = [
      for (final item in items)
        if (!standsAbove(item.placement))
          if (zone.wallOf(item.placement.start) case final start when cells.any((cell) => cell.day == start.day))
            start.minute,
    ];
    return starts.fold(_morning, math.min);
  }

  BoardResource? resource(String? id) => resources.where((r) => r.id == id).firstOrNull;

  String noteOf(BoardItem<T> item) => note?.call(item) ?? resource(item.placement.resourceId)?.title ?? '';

  /// Why [day] is closed, as short as it can be said; null where it has no reason of its own.
  String? whyClosed(BuildContext context, Day day) {
    final reason = hours.closures[day];
    return reason == '' ? BoardScope.wordsOf(context).closedOn('') : reason;
  }

  /// What a screen reader says of [day]: its name, whether it is today, that it is closed and why, and how many items stand
  /// on it where [count] is known and matters.
  String dayWords(BuildContext context, Day day, {int? count}) {
    final words = BoardScope.wordsOf(context);
    return [
      words.day(day),
      if (day == BoardScope.todayOf(context)) words.today,
      if (!hours.isOpenOn(day)) words.closedOn(hours.closures[day] ?? ''),
      if (count != null) words.items(count),
    ].join(', ');
  }

  /// How [item] stands, in the host's words for it or the board's own; empty for one that simply stands.
  String standingOf(BuildContext context, BoardItem<T> item) {
    final words = BoardScope.wordsOf(context);
    return switch (item.status) {
      ItemStatus.confirmed => '',
      _ when item.statusWords.isNotEmpty => item.statusWords,
      ItemStatus.waiting => words.waiting,
      ItemStatus.cancelled => words.cancelled,
    };
  }

  /// What a screen reader says of [item], and what a mouse resting on it shows: everything, also what a tile has no room
  /// for.
  String wordsFor(BuildContext context, BoardItem<T> item, {bool titled = true}) {
    final words = BoardScope.wordsOf(context);
    return [
      if (titled) item.title,
      placementWords(context, item.placement),
      if (item.placement.allDay && note == null) words.allDay,
      noteOf(item),
      ...item.detail.split('\n'),
      standingOf(context, item),
    ].where((part) => part.isNotEmpty).join(', ');
  }
}
