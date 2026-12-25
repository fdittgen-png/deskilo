// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5217 -- the words of a recurring expense's cadence: why a typed interval or count is not taken, and what valid
// entries come to (the first due dates and when it stops) before the schedule is sent.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/schedule_cadence.dart';

/// The sentence under the interval ([every]) or the count field for [problem]; null when it is taken.
String? scheduleCadenceProblemText(AppLocalizations l10n, CadenceProblem? problem, {required bool every}) =>
    switch (problem) {
      null => null,
      _ when every => l10n.scheduleEveryProblem(scheduleEveryMax),
      _ => l10n.scheduleTimesProblem(scheduleRepeatMax),
    };

/// The first due dates of a valid cadence and when it stops.
class ScheduleCadencePreview extends StatelessWidget {
  const ScheduleCadencePreview({
    required this.startsOn,
    required this.unit,
    required this.every,
    required this.repeatCount,
    required this.endsOn,
    this.today,
    super.key,
  });

  /// The business's day, for a contract whose past periods are written when it is saved: they are counted here and the next
  /// dates follow today. Null: the first dates are shown from the start.
  final DateTime? today;

  final DateTime startsOn;
  final ScheduleUnit unit;
  final int every;
  final int? repeatCount;
  final DateTime? endsOn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = appFormatOf(context).dates(DateShape.date);
    final rhythm = (startsOn: startsOn, unit: unit, every: every, repeatCount: repeatCount, endsOn: endsOn);
    final day = today;
    final past = day == null ? null : schedulePastPeriods(rhythm, today: day);
    final next = day != null
        ? scheduleDatesAfter(rhythm, today: day)
        : scheduleFirstDates(startsOn: startsOn, unit: unit, every: every, repeatCount: repeatCount, endsOn: endsOn);
    final ends = endsOn;
    final stops = switch (repeatCount) {
      final count? => l10n.scheduleStopsAfter(count),
      null when ends != null => l10n.scheduleStopsOn(dates.format(ends)),
      null => l10n.scheduleRunsUntilEnded,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(
          [
            if (past != null) l10n.recurringCostPastPeriods(past.count, dates.format(past.first), dates.format(past.last)),
            if (next.isNotEmpty || past == null) l10n.scheduleNextDates(next.map(dates.format).join(', ')),
            stops,
          ].join('\n'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
