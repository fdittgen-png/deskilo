// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business set for its calendars, read into the board: its hours with one more on each side, its days, its steps
// in whole ones of the booking grid, the view on each width. A value this app does not know, and a server without the
// settings, read as the registry's own.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/core/ui/board/board_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

final _definitions = {
  for (final row in jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List)
    if (SettingDefinition.fromJson(row) case final d) d.key: d,
};

BoardPreferences _with(Map<String, Object> chosen) => BoardPreferences.of(
  SettingsSet(_definitions, {for (final d in _definitions.values) d.key: d.defaultValue, ...chosen}),
);

final _hours = OpenHours.same(const [1, 2, 3, 4, 5], from: 8 * 60 + 30, to: 18 * 60);

BoardOptions _options(BoardPreferences of, {OpenHours? hours, int grid = 1}) =>
    of.options(hours: hours ?? _hours, firstWeekday: 1, grid: grid);

void main() {
  test('the registry\'s own: a day on a phone, a week at a desk, the opening hours with room around them', () {
    for (final set in [BoardPreferences.defaults, _with(const {})]) {
      expect((set.first(wide: false), set.first(wide: true)), (BoardPeriod.day, BoardPeriod.week));
      final options = _options(set);
      expect(options.shown, (from: 7 * 60, to: 19 * 60));
      expect((options.weekdays.length, options.step, options.newItemMinutes, options.editable), (7, 15, 60, true));
      expect((set.colour, set.ask, set.compact), (CalendarColour.what, CalendarAsk.others, false));
    }
  });

  test('what the business chose', () {
    final set = _with(const {
      'calendar.view_narrow': 'three_days',
      'calendar.view_wide': 'month',
      'calendar.hours': 'day',
      'calendar.weekdays': 'open',
      'calendar.step_minutes': 20,
      'calendar.new_minutes': 45,
      'calendar.edit_on_board': false,
      'calendar.colour': 'who',
      'calendar.ask_before': 'always',
      'calendar.density': 'compact',
    });
    expect((set.first(wide: false), set.first(wide: true)), (BoardPeriod.threeDays, BoardPeriod.month));
    final options = _options(set, grid: 15);
    expect(options.shown, (from: 0, to: minutesPerDay));
    expect(options.weekdays, {1, 2, 3, 4, 5});
    expect((options.step, options.newItemMinutes, options.editable), (30, 45, false), reason: 'twenty in quarters');
    expect((set.colour, set.ask, set.compact), (CalendarColour.who, CalendarAsk.always, true));
  });

  test('a business without hours shows whole days, and all of them', () {
    final options = _options(_with(const {'calendar.weekdays': 'open'}), hours: OpenHours.always);
    expect(options.shown, (from: 0, to: minutesPerDay));
    expect(options.weekdays, hasLength(7));
  });

  test('a value nobody knows reads as the registry\'s own', () {
    final set = _with(const {'calendar.colour': 'mood', 'calendar.view_wide': 'decade', 'calendar.step_minutes': 'x'});
    expect((set.colour, set.first(wide: true), _options(set).step), (CalendarColour.what, BoardPeriod.week, 15));
  });
}
