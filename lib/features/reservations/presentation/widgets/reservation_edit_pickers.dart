// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two pickers of a booking's edit flow, moved out of
// reservation_detail_actions.dart unchanged (#3843): the repeat modality
// and the half-day window. #4795 slice 7: each a menu under the edit
// button at the desk, a sheet on a phone (choice_menu.dart).
import 'package:flutter/material.dart';

import '../../../../core/l10n/lexicon.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/reservation_repository.dart';

/// Repeat-modality picker for the edit flow (spec §5.2): the same
/// choices as the booking sheet's Repeat dropdown, as tappable rows.
Future<SeriesPattern?> pickSeriesPattern(
  BuildContext context,
  AppLocalizations l10n, {
  BuildContext? anchor,
}) {
  MenuChoice<SeriesPattern> row(
    String key,
    SeriesPattern? p,
    String label,
    IconData icon,
  ) => MenuChoice<SeriesPattern>(
    key: ValueKey(key),
    label: label,
    value: p,
    leading: Icon(icon),
  );
  return showChoiceMenu<SeriesPattern>(context, [
    row('edit-repeat-none', null, l10n.repeatNone, Icons.event_outlined),
    row('edit-repeat-daily', SeriesPattern.daily, l10n.repeatDaily, Icons.repeat),
    row(
      'edit-repeat-weekdays',
      SeriesPattern.weekdays,
      l10n.repeatWeekdays,
      Icons.work_outline,
    ),
    row(
      'edit-repeat-weekly',
      SeriesPattern.weekly,
      l10n.repeatWeekly,
      Icons.view_week_outlined,
    ),
  ], anchor: anchor);
}

/// The half-day window to book: [morning], [afternoon] or [fullDay] of the
/// day, as the caller builds them.
Future<T?> pickHalfDayWindow<T>(
  BuildContext context,
  AppLocalizations l10n, {
  required T morning,
  required T afternoon,
  required T fullDay,
  BuildContext? anchor,
}) {
  MenuChoice<T> row(String key, T value, String label, IconData icon) =>
      MenuChoice<T>(
        key: ValueKey(key),
        label: label,
        value: value,
        leading: Icon(icon),
      );
  return showChoiceMenu<T>(context, [
    row(
      'edit-window-am',
      morning,
      lexiconText(context, key: 'planMorningChip', fallback: l10n.planMorningChip),
      Icons.wb_twilight_outlined,
    ),
    row(
      'edit-window-pm',
      afternoon,
      lexiconText(context, key: 'planAfternoonChip', fallback: l10n.planAfternoonChip),
      Icons.wb_sunny_outlined,
    ),
    row(
      'edit-window-day',
      fullDay,
      lexiconText(context, key: 'reserveFullDayChip', fallback: l10n.reserveFullDayChip),
      Icons.today_outlined,
    ),
  ], anchor: anchor);
}
