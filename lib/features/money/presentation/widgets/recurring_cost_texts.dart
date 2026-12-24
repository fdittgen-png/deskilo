// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a recurring cost of the business: its amount with its rhythm, and where it stands.
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/recurring_cost.dart';
import 'expense_schedule_texts.dart';

/// [amountCents] in the business's currency.
String recurringAmountText(AppFormat format, int amountCents) =>
    format.moneyIn(WorkspaceCurrency.code).formatMinor(amountCents);

/// The amount of [price] with how often it comes: "EUR 24.99, monthly". Its count and its end are said by the state.
String recurringPriceText(AppLocalizations l10n, AppFormat format, ExpenseSchedule price) =>
    '${recurringAmountText(format, price.amountCents)} · ${scheduleRhythmText(l10n, price)}';

/// Where [cost] stands: running, ends on a day, or ended on one.
String recurringStateText(AppLocalizations l10n, AppFormat format, RecurringCost cost) {
  final until = cost.until;
  final day = until == null ? null : format.dates(DateShape.date).format(until);
  return switch (cost.state) {
    RecurringCostState.ending when day != null => l10n.recurringCostEndsOn(day),
    RecurringCostState.ended when day != null => l10n.recurringCostEndedOn(day),
    RecurringCostState.ended => l10n.recurringCostEndedChip,
    _ => l10n.recurringCostRunning,
  };
}
