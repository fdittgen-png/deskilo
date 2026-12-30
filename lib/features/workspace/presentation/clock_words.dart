// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words the banner and the page of the chosen date share.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_clock.dart';

/// A moment on the [clock] of the business: its date and its time.
String clockMoment(AppFormat format, WorkspaceClock clock, DateTime instant) {
  final wall = clock.wall(instant);
  return '${format.dates(DateShape.date).format(wall)}, ${format.wallTime(wall)}';
}

/// The jobs each day runs, in their order, with their names.
Map<String, String> clockDayJobs(AppLocalizations l10n) => {
  'deskilo-payment-reminders': l10n.instanceJobNamePaymentReminders,
  'deskilo-expense-schedules': l10n.instanceJobNameExpenseSchedules,
  'deskilo-member-terms': l10n.instanceJobNameMemberTerms,
  'deskilo-billing-invoices': l10n.instanceJobNameBillingInvoices,
};

/// What a job of the day is called; a day that stopped before its first job has no name of its own.
String clockJobName(AppLocalizations l10n, String job) => clockDayJobs(l10n)[job] ?? l10n.systemDateDayItself;

/// A day of the business as the server writes it, in the words of the reader.
String clockDay(AppFormat format, String day) => format.dates(DateShape.date).format(DateTime.parse(day));

/// Why no date can be chosen for a business.
String clockRefusalText(AppLocalizations l10n, ClockRefusal reason) => switch (reason) {
  ClockRefusal.real => l10n.refusalClockReal,
  ClockRefusal.wasReal => l10n.refusalClockWasReal,
  ClockRefusal.switchedOff => l10n.refusalClockOff,
  ClockRefusal.liveTse => l10n.refusalClockLiveTse,
};
