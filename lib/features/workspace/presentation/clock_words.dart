// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words the banner and the page of the chosen date share.
import '../../../core/i18n/app_format.dart';
import '../../../core/instance/installation_job_words.dart';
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

/// What a job of the day is called, those of the minute and the hour too; a day that stopped before its first job has no name of its own.
String clockJobName(AppLocalizations l10n, String job) =>
    job == clockDayItself ? l10n.systemDateDayItself : installationJobTitle(l10n, job.replaceFirst('deskilo-', ''));

/// Why a day [stopped] and what to do about it; null when the server does not say why.
String? stoppedDayText(AppLocalizations l10n, StoppedDay stopped) => switch (StopReason.of(stopped)) {
  null => null,
  StopReason.approvalRequired => l10n.systemDateWhyApproval,
  StopReason.issuingClosed => l10n.systemDateWhyClosed,
  StopReason.businessDetailsMissing => l10n.systemDateWhyBusiness,
  StopReason.customerDetailsMissing => l10n.systemDateWhyCustomer,
  StopReason.vatNumberUnverified => l10n.systemDateWhyVat,
  StopReason.invoiceDetailsMissing => l10n.systemDateWhyInvoice,
  StopReason.rule => l10n.systemDateWhyRule,
  StopReason.fault => l10n.systemDateWhyFault,
};

/// The codes support asks for: the one of the stop and the job's own, never a word of the server.
String? stoppedDayCodes(StoppedDay stopped) {
  final codes = {?stopped.code, if (stopped.reason case final own? when RegExp(r'^[A-Z0-9]{5}$').hasMatch(own)) own};
  return codes.isEmpty ? null : codes.join(' · ');
}

/// A day of the business as the server writes it, in the words of the reader.
String clockDay(AppFormat format, String day) => format.dates(DateShape.date).format(DateTime.parse(day));

/// Why no date can be chosen for a business.
String clockRefusalText(AppLocalizations l10n, ClockRefusal reason) => switch (reason) {
  ClockRefusal.real => l10n.refusalClockReal,
  ClockRefusal.wasReal => l10n.refusalClockWasReal,
  ClockRefusal.switchedOff => l10n.refusalClockOff,
  ClockRefusal.liveTse => l10n.refusalClockLiveTse,
};
