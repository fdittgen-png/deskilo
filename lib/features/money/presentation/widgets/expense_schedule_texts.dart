// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the wording of a recurring expense: its rule (#767), its supplier, its status and its unit, and whether it can still fall due.
import 'package:intl/intl.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/expense_schedule.dart';

/// How often [s] falls due, without its count or its end: "monthly", "every 2 weeks".
String scheduleRhythmText(AppLocalizations l10n, ExpenseSchedule s) {
  final unit = switch (s.unit) {
    ScheduleUnit.day => s.every == 1 ? (l10n.scheduleDaily) : null,
    ScheduleUnit.week => s.every == 1 ? (l10n.scheduleWeekly) : null,
    ScheduleUnit.month => s.every == 1 ? (l10n.scheduleMonthly) : null,
    ScheduleUnit.year => s.every == 1 ? (l10n.scheduleYearly) : null,
  };
  return unit ??
      switch (s.unit) {
        ScheduleUnit.day => l10n.scheduleEveryDays(s.every),
        ScheduleUnit.week => l10n.scheduleEveryWeeks(s.every),
        ScheduleUnit.month => l10n.scheduleEveryMonths(s.every),
        ScheduleUnit.year => l10n.scheduleEveryMonths(s.every * 12),
      };
}

/// #767 — the localized wording of one recurrence rule: "every 2 weeks,
/// 12 times", "monthly until 31.12.2026", "every 10 days".
String scheduleRuleText(
  AppLocalizations l10n,
  ExpenseSchedule s,
  DateFormat dates,
) => [
  scheduleRhythmText(l10n, s),
  if (s.repeatCount != null) l10n.scheduleTimes(s.repeatCount!),
  if (s.endsOn != null) l10n.scheduleUntil(dates.format(s.endsOn!)),
].join(' · ');

/// ' · pays ACME' when the schedule names a supplier.
String schedulePays(AppLocalizations l10n, String? supplier) =>
    supplier == null ? '' : l10n.schedulePaysSupplier(supplier);

/// Whether [s] can still produce a due date.
///
/// `rejected` and `ended` never will: the first was refused by the
/// validators, the second was stopped. Both belong in the record and
/// neither belongs in the list of what the space pays for.
bool scheduleStillFires(ExpenseSchedule s) =>
    s.status == ScheduleStatus.pending || s.status == ScheduleStatus.active;

/// A schedule's state, as the list names it.
String scheduleStatusText(AppLocalizations l10n, ScheduleStatus status) =>
    switch (status) {
      ScheduleStatus.pending => l10n.scheduleStatusPending,
      ScheduleStatus.active => l10n.scheduleStatusActive,
      ScheduleStatus.rejected => l10n.scheduleStatusRejected,
      ScheduleStatus.ended => l10n.scheduleStatusEnded,
    };

/// The unit a schedule repeats in, as its picker names it.
String scheduleUnitText(AppLocalizations l10n, ScheduleUnit u) => switch (u) {
  ScheduleUnit.day => l10n.scheduleUnitDays,
  ScheduleUnit.week => l10n.scheduleUnitWeeks,
  ScheduleUnit.month => l10n.scheduleUnitMonths,
  ScheduleUnit.year => l10n.scheduleUnitYears,
};
