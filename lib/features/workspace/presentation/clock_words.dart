// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words the banner and the page of the chosen date share.
import '../../../core/i18n/app_format.dart';
import '../../../core/time/workspace_time.dart';
import '../../../l10n/app_localizations.dart';

/// A moment on the clock of the business: its date and its time.
String clockMoment(AppFormat format, DateTime instant) {
  final wall = WorkspaceTime.wall(instant);
  return '${format.dates(DateShape.date).format(wall)}, ${format.wallTime(wall)}';
}

/// What a job of the day is called.
String clockJobName(AppLocalizations l10n, String job) => switch (job) {
  'deskilo-payment-reminders' => l10n.instanceJobNamePaymentReminders,
  'deskilo-expense-schedules' => l10n.instanceJobNameExpenseSchedules,
  'deskilo-member-terms' => l10n.instanceJobNameMemberTerms,
  'deskilo-billing-invoices' => l10n.instanceJobNameBillingInvoices,
  'day' => l10n.systemDateDayItself,
  _ => job,
};

/// The jobs each day runs, in their order.
const clockDayJobs = ['deskilo-payment-reminders', 'deskilo-expense-schedules', 'deskilo-member-terms', 'deskilo-billing-invoices'];

/// A day of the business as the server writes it, in the words of the reader.
String clockDay(AppFormat format, String day) => format.dates(DateShape.date).format(DateTime.parse(day));

/// Why no date can be chosen for a business.
String clockRefusalText(AppLocalizations l10n, String reason) => switch (reason) {
  'was_real' => l10n.refusalClockWasReal,
  'switched_off' => l10n.refusalClockOff,
  'live_tse' => l10n.refusalClockLiveTse,
  _ => l10n.refusalClockReal,
};
