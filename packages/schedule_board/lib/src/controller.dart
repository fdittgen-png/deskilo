// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

/// Where a board looks: which days, in which form, how close. The host loads the items of [weeks], keeps the state
/// wherever it likes (an address, a preference) and hears of every step.
class BoardController extends ChangeNotifier {
  BoardController({
    required this._anchor,
    this._period = BoardPeriod.week,
    this._form = BoardForm.times,
    this._rows,
    this.firstWeekday = DateTime.monday,
  }) : repeats = false;

  /// One week that stands for every week, a pattern: its days are weekdays, and no step leads out of it. The host gives
  /// its items a place in [weeks], on the clock of [UtcZone], and words that name a day without its date.
  BoardController.everyWeek({
    this._period = BoardPeriod.week,
    this._form = BoardForm.times,
    this._rows,
    this.firstWeekday = DateTime.monday,
  }) : repeats = true,
       _anchor = Day.of(2001, 1, 1).startOfWeek(firstWeekday);

  static const double _closest = 4, _farthest = 0.5;

  final int firstWeekday;

  /// Whether this is the board of [BoardController.everyWeek].
  final bool repeats;
  Day _anchor;
  BoardPeriod _period;
  BoardForm _form;
  String? _rows;
  double _zoom = 1;
  String? _selected;

  Day get anchor => _anchor;
  BoardPeriod get period => _period;
  BoardForm get form => _form;

  /// What the rows stand for, by the host's own name for it, where it offers more than one: rooms, or teachers.
  String? get rows => _rows;

  /// How large an hour is drawn, 1 being the look's own size.
  double get zoom => _zoom;

  /// The item whose handles are shown, or whose details the host shows beside the board.
  String? get selected => _selected;

  /// The days shown.
  DayRange get range => _period.rangeOf(_anchor, firstWeekday: firstWeekday);

  /// The days to load: the whole weeks around [range]. A month draws the days of its neighbours too, and a phone the week
  /// above its day.
  DayRange get weeks => DayRange(
    range.first.startOfWeek(firstWeekday),
    range.last.startOfWeek(firstWeekday) + (DateTime.daysPerWeek - 1),
  );

  /// A week that stands for every week has no month.
  set period(BoardPeriod value) =>
      _set(() => _period = value, _period != value && !(repeats && value == BoardPeriod.month));
  set form(BoardForm value) => _set(() => _form = value, _form != value);
  set zoom(double value) {
    final next = value.clamp(_farthest, _closest);
    _set(() => _zoom = next, _zoom != next);
  }

  set selected(String? value) => _set(() => _selected = value, _selected != value);

  /// Shows the board as [form], its rows standing for [rows] where that is said.
  void show(BoardForm form, {String? rows}) => _set(() {
    _form = form;
    _rows = rows ?? _rows;
  }, form != _form || rows != null && rows != _rows);

  /// Shows [day], in [period] when one is given; of a week that stands for every week, the same weekday.
  void goTo(Day day, {BoardPeriod? period}) {
    final week = _anchor.startOfWeek(firstWeekday);
    final to = repeats ? week + day.since(week) % DateTime.daysPerWeek : day;
    _set(() {
      _anchor = to;
      _period = period ?? _period;
    }, to != _anchor || period != null && period != _period);
  }

  /// One period later, or earlier with a negative [by].
  void step(int by) => goTo(_period.step(_anchor, by));

  void _set(void Function() change, bool changes) {
    if (!changes) return;
    change();
    notifyListeners();
  }
}
