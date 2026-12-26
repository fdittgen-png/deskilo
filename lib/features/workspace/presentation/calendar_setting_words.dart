// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the calendar's settings: the hours and days it shows, its steps, the view it opens with, what a colour
// stands for, and how entries are changed on it. Read by `settings_labels.dart` and, for the choices, by
// `setting_value_text.dart`; a key that is not the calendar's goes on to the setup goal's and the appointments' words, then
// to [rest].
import '../../../l10n/app_localizations.dart';
import 'appointment_setting_words.dart';
import 'setup_goal_setting_words.dart';

/// The name of the calendar setting [key], else what [rest] says of it.
String calendarSettingLabel(AppLocalizations l10n, String key, String Function(AppLocalizations, String) rest) =>
    switch (key) {
      'calendar.hours' => l10n.settingLabelCalendarHours,
      'calendar.weekdays' => l10n.settingLabelCalendarWeekdays,
      'calendar.step_minutes' => l10n.settingLabelCalendarStepMinutes,
      'calendar.new_minutes' => l10n.settingLabelCalendarNewMinutes,
      'calendar.view_wide' => l10n.settingLabelCalendarViewWide,
      'calendar.view_narrow' => l10n.settingLabelCalendarViewNarrow,
      'calendar.colour' => l10n.settingLabelCalendarColour,
      'calendar.density' => l10n.settingLabelCalendarDensity,
      'calendar.edit_on_board' => l10n.settingLabelCalendarEditOnBoard,
      'calendar.ask_before' => l10n.settingLabelCalendarAskBefore,
      _ => setupGoalSettingLabel(l10n, key, (l, k) => appointmentSettingLabel(l, k, rest)),
    };

/// The hint of the calendar setting [key], else what [rest] says of it.
String? calendarSettingHint(AppLocalizations l10n, String key, String? Function(AppLocalizations, String) rest) =>
    switch (key) {
      'calendar.hours' => l10n.settingHintCalendarHours,
      'calendar.weekdays' => l10n.settingHintCalendarWeekdays,
      'calendar.step_minutes' => l10n.settingHintCalendarStepMinutes,
      'calendar.new_minutes' => l10n.settingHintCalendarNewMinutes,
      'calendar.view_wide' => l10n.settingHintCalendarViewWide,
      'calendar.view_narrow' => l10n.settingHintCalendarViewNarrow,
      'calendar.colour' => l10n.settingHintCalendarColour,
      'calendar.density' => l10n.settingHintCalendarDensity,
      'calendar.edit_on_board' => l10n.settingHintCalendarEditOnBoard,
      'calendar.ask_before' => l10n.settingHintCalendarAskBefore,
      _ => setupGoalSettingHint(l10n, key, (l, k) => appointmentSettingHint(l, k, rest)),
    };

/// The name of the choice [value] of the calendar setting [key]; null when [key] is not one of them or the value is one
/// this app does not name.
String? calendarChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  ('calendar.view_wide' || 'calendar.view_narrow', 'day') => l10n.calendarDay,
  ('calendar.view_wide' || 'calendar.view_narrow', 'three_days') => l10n.boardThreeDays,
  ('calendar.view_wide' || 'calendar.view_narrow', 'week') => l10n.calendarViewWeek,
  ('calendar.view_wide' || 'calendar.view_narrow', 'month') => l10n.reserveMonthView,
  ('calendar.hours', 'opening') => l10n.settingChoiceCalendarHoursOpening,
  ('calendar.hours', 'day') => l10n.settingChoiceCalendarHoursDay,
  ('calendar.weekdays', 'all') => l10n.settingChoiceCalendarWeekdaysAll,
  ('calendar.weekdays', 'open') => l10n.settingChoiceCalendarWeekdaysOpen,
  ('calendar.colour', 'what') => l10n.settingChoiceCalendarColourWhat,
  ('calendar.colour', 'who') => l10n.settingChoiceCalendarColourWho,
  ('calendar.colour', 'where') => l10n.settingChoiceCalendarColourWhere,
  ('calendar.density', 'roomy') => l10n.settingChoiceCalendarDensityRoomy,
  ('calendar.density', 'compact') => l10n.settingChoiceCalendarDensityCompact,
  ('calendar.ask_before', 'never') => l10n.settingChoiceCalendarAskBeforeNever,
  ('calendar.ask_before', 'others') => l10n.settingChoiceCalendarAskBeforeOthers,
  ('calendar.ask_before', 'always') => l10n.settingChoiceCalendarAskBeforeAlways,
  _ => null,
};
