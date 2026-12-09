// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Morning / Afternoon / Full day under half-day granularity — the same language as the hub chips, but here it
// edits the booking's window. #4746 -- apart from the booking sheet's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/l10n/lexicon.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../plan/domain/half_day_windows.dart';

class BookingPeriodChips extends StatelessWidget {
  const BookingPeriodChips({super.key, required this.day, required this.window, required this.onSelect});

  /// The workspace-local day the booking sits on.
  final DateTime day;

  /// The window being edited: the chip that matches it exactly is selected.
  final ({DateTime start, DateTime end}) window;
  final ValueChanged<({DateTime start, DateTime end})> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget chip(String key, String label, HalfDayWindow w) => ChoiceChip(
          key: ValueKey(key),
          label: Text(label),
          selected: window.start.isAtSameMomentAs(w.start) && window.end.isAtSameMomentAs(w.end),
          onSelected: (_) => onSelect((start: w.start, end: w.end)),
        );
    // The chips stand AppSpacing.sm apart, as they did with 2 on each side and AppSpacing.xs between (#4421).
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        chip('booking-am', lexiconText(context, key: 'planMorningChip', fallback: l10n.planMorningChip),
            HalfDayWindows.morning(day)),
        chip('booking-pm', lexiconText(context, key: 'planAfternoonChip', fallback: l10n.planAfternoonChip),
            HalfDayWindows.afternoon(day)),
        chip('booking-day', lexiconText(context, key: 'reserveFullDayChip', fallback: l10n.reserveFullDayChip),
            HalfDayWindows.fullDay(day)),
      ],
    );
  }
}
