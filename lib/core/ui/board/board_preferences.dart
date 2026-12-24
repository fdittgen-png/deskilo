// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business set for its calendars (Settings, Calendar). A page without a business, and a server that does not know
// a setting yet, read the registry's defaults.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../settings/active_settings.dart';
import '../../settings/setting_defaults.g.dart';
import '../../settings/settings.dart';

/// What a colour stands for: the class or the kind of place, the person, the room or the place.
enum CalendarColour { what, who, where }

/// When the calendar asks before an entry is moved.
enum CalendarAsk { never, others, always }

enum _Density { roomy, compact }

enum _Hours { opening, day }

enum _Weekdays { all, open }

/// The words of the periods, in a setting and in an address.
const boardPeriodWords = {
  'day': BoardPeriod.day,
  'three_days': BoardPeriod.threeDays,
  'week': BoardPeriod.week,
  'month': BoardPeriod.month,
};

@immutable
class BoardPreferences {
  const BoardPreferences._(this._read);

  /// What the registry says where no business did.
  static final defaults = BoardPreferences._((key, fallback) => fallback);

  factory BoardPreferences.of(SettingsSet settings) =>
      BoardPreferences._((key, fallback) => settings.definitions.containsKey(key) ? settings.effective[key] : fallback);

  final Object? Function(String key, Object fallback) _read;

  /// The view the calendar opens with.
  BoardPeriod first({required bool wide}) => wide
      ? boardPeriodWords[_read('calendar.view_wide', SettingDefaults.calendarViewWide)] ?? BoardPeriod.week
      : boardPeriodWords[_read('calendar.view_narrow', SettingDefaults.calendarViewNarrow)] ?? BoardPeriod.day;

  CalendarColour get colour => _choice(CalendarColour.values, 'calendar.colour', SettingDefaults.calendarColour);

  CalendarAsk get ask => _choice(CalendarAsk.values, 'calendar.ask_before', SettingDefaults.calendarAskBefore);

  bool get compact => _choice(_Density.values, 'calendar.density', SettingDefaults.calendarDensity) == _Density.compact;

  /// The board of a business open at [hours], in weeks from [firstWeekday] on. [grid] is the step its bookings must keep:
  /// a hand moves in whole ones of it; [atLeast] the shortest entry it takes.
  BoardOptions options({required OpenHours hours, required int firstWeekday, int grid = 1, int atLeast = 0}) {
    final step = _minutes('calendar.step_minutes', SettingDefaults.calendarStepMinutes);
    final open = [for (final spans in hours.byWeekday.values) ...spans];
    final whole = open.isEmpty || _choice(_Hours.values, 'calendar.hours', SettingDefaults.calendarHours) == _Hours.day;
    final days = {
      for (final MapEntry(key: weekday, value: spans) in hours.byWeekday.entries)
        if (spans.isNotEmpty) weekday,
    };
    final only =
        days.isNotEmpty &&
        _choice(_Weekdays.values, 'calendar.weekdays', SettingDefaults.calendarWeekdays) == _Weekdays.open;
    return BoardOptions(
      firstWeekday: firstWeekday,
      weekdays: only ? days : const {1, 2, 3, 4, 5, 6, 7},
      shown: whole ? (from: 0, to: minutesPerDay) : _around(open),
      step: (step + grid - 1) ~/ grid * grid,
      newItemMinutes: math.max(atLeast, _minutes('calendar.new_minutes', SettingDefaults.calendarNewMinutes)),
      editable: _read('calendar.edit_on_board', SettingDefaults.calendarEditOnBoard) == true,
    );
  }

  /// The stored choice, or the registry's own where this app does not know it.
  T _choice<T extends Enum>(List<T> values, String key, String fallback) {
    final names = values.asNameMap();
    return names[_read(key, fallback)] ?? names[fallback]!;
  }

  int _minutes(String key, int fallback) => switch (_read(key, fallback)) {
    final int minutes => minutes,
    _ => fallback,
  };

  /// The whole hours around [open], and one more on each side.
  static MinuteSpan _around(List<MinuteSpan> open) {
    final from = open.map((span) => span.from).reduce((a, b) => a < b ? a : b) ~/ 60 * 60;
    final to = (open.map((span) => span.to).reduce((a, b) => a > b ? a : b) / 60).ceil() * 60;
    return (from: from < 60 ? 0 : from - 60, to: to > minutesPerDay - 60 ? minutesPerDay : to + 60);
  }
}

/// The active business's calendar settings.
final boardPreferencesProvider = Provider<BoardPreferences>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return settings == null ? BoardPreferences.defaults : BoardPreferences.of(settings);
});
