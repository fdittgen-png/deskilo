// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-c -- how the invoicing home says things: each status of the final
// list in words and its tone (every status is a word as well as a colour),
// and what each "To do" entry is called. One place, so a row, a chip and a
// page cannot say the same state two ways.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/capitalize.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart';
import '../../application/receivables_answers.dart';
import 'invoicing_dates.dart';

/// The tone of a status (#3587's final list).
StatusTone statusToneOf(InvoiceStatusKind kind) => switch (kind) {
  InvoiceStatusKind.late ||
  InvoiceStatusKind.lateReminderSent ||
  InvoiceStatusKind.lateEveryReminderSent ||
  InvoiceStatusKind.eInvoiceRejected => StatusTone.due,
  InvoiceStatusKind.paymentDeclared ||
  InvoiceStatusKind.awaitingCustomer ||
  InvoiceStatusKind.paymentToMatch ||
  InvoiceStatusKind.awaitingSecondApproval => StatusTone.info,
  InvoiceStatusKind.onHold ||
  InvoiceStatusKind.refundOwed => StatusTone.warn,
  InvoiceStatusKind.paid ||
  InvoiceStatusKind.settledWithCredit ||
  InvoiceStatusKind.refunded => StatusTone.ok,
  InvoiceStatusKind.draft ||
  InvoiceStatusKind.dueIn ||
  InvoiceStatusKind.dueToday ||
  InvoiceStatusKind.noDueDate ||
  InvoiceStatusKind.partlyPaid ||
  InvoiceStatusKind.cancelled ||
  InvoiceStatusKind.credited ||
  InvoiceStatusKind.takenOff ||
  InvoiceStatusKind.regrouped => StatusTone.neutral,
};

/// The state of [r] for a table: [state] is the one word of its pill, [beside] what goes with it (that it is a credit
/// note, the reminder, the amounts), or nothing. A page that has the room says both in one ([statusWordsOf]).
({String state, String beside}) statusInTwoOf(
  AppLocalizations l,
  AppFormat format,
  Receivable r,
  InvoiceStatus s,
  DateTime today,
) {
  final money = format.moneyIn(r.currency).formatMinor;
  final (state, beside) = switch (s.kind) {
    InvoiceStatusKind.lateReminderSent => (l.invoicingDaysLate(s.number), l.invoicingReminderLevelSent(s.level)),
    InvoiceStatusKind.lateEveryReminderSent => (l.invoicingDaysLate(s.number), l.invoicingEveryReminderSent),
    InvoiceStatusKind.dueToday when s.number > 0 => (
      l.invoicingStatusDueToday,
      l.invoicingStatusPartlyPaid(money(s.number)),
    ),
    InvoiceStatusKind.partlyPaid => (l.financesPartlyPaid, l.invoicingStateOpenOf(money(s.number))),
    InvoiceStatusKind.settledWithCredit => (
      l.invoicingStateSettled,
      l.invoicingStateSettledOf(money(s.number), money(s.level)),
    ),
    _ => (statusWordsOf(l, format, r, s, today), ''),
  };
  // A credit note says so: its other words are an invoice's too.
  return (
    state: state,
    beside: [if (r.isCreditNote) l.acctKindCreditNote, if (beside.isNotEmpty) capitalizeFirst(beside, locale: l.localeName)]
        .join(' · '),
  );
}

/// The day of an invoice due today, then what is left of it where a part is
/// paid.
List<String> _dueTodayParts(
  AppLocalizations l,
  AppFormat format,
  Receivable r,
  InvoiceStatus s,
) => [
  l.invoicingStatusDueToday,
  if (s.number > 0)
    l.invoicingStatusPartlyPaid(format.moneyIn(r.currency).formatMinor(s.number)),
];

/// [dated] with the day of [on], or [undated] where no day was recorded.
String _onDay(
  DateTime? on, {
  required String undated,
  required String Function(DateTime day) dated,
}) => on == null ? undated : dated(on);

/// The status [s] of [r] in words, its amounts and days as the reader writes
/// them.
String statusWordsOf(
  AppLocalizations l,
  AppFormat format,
  Receivable r,
  InvoiceStatus s,
  DateTime today,
) {
  String day(DateTime d) => invoicingDay(format, d, today);
  return switch (s.kind) {
    InvoiceStatusKind.draft => l.invoicingStatusDraft,
    InvoiceStatusKind.dueIn => l.invoicingDueIn(s.number),
    InvoiceStatusKind.dueToday => _dueTodayParts(l, format, r, s).join(' · '),
    InvoiceStatusKind.late => l.invoicingDaysLate(s.number),
    InvoiceStatusKind.lateReminderSent => l.invoicingStatusReminderSent(
      s.number,
      s.level,
    ),
    InvoiceStatusKind.lateEveryReminderSent =>
      l.invoicingStatusEveryReminderSent(s.number),
    InvoiceStatusKind.paymentDeclared =>
      _onDay(
        r.declaredOn,
        undated: l.invoicingStatusSaysPaidUndated,
        dated: (d) => l.invoicingStatusSaysPaid(day(d)),
      ),
    InvoiceStatusKind.awaitingCustomer => l.invoicingStatusAwaitingCustomer,
    InvoiceStatusKind.paymentToMatch => l.invoicingStatusToMatch,
    InvoiceStatusKind.awaitingSecondApproval => l.invoicingStatusSecondApproval,
    InvoiceStatusKind.onHold => l.invoicingStatusOnHold,
    InvoiceStatusKind.eInvoiceRejected => l.invoicingStatusRejected,
    InvoiceStatusKind.noDueDate => l.biCustomerCohortUnknownDue,
    InvoiceStatusKind.partlyPaid => l.invoicingStatusPartlyPaid(
      format.moneyIn(r.currency).formatMinor(s.number),
    ),
    InvoiceStatusKind.paid =>
      _onDay(
        r.paidOn,
        undated: l.invoicingStatusPaidUndated,
        dated: (d) => l.invoicingStatusPaid(day(d)),
      ),
    InvoiceStatusKind.settledWithCredit => l.invoicingStatusSettled(
      format.moneyIn(r.currency).formatMinor(s.number),
      format.moneyIn(r.currency).formatMinor(s.level),
    ),
    InvoiceStatusKind.takenOff => l.invoicingStatusTakenOff,
    InvoiceStatusKind.cancelled => l.invoicingStatusCancelled,
    InvoiceStatusKind.credited => l.invoicingStatusCredited,
    InvoiceStatusKind.regrouped => l.invoicingStatusRegrouped(r.regroupedInto),
    InvoiceStatusKind.refundOwed => l.invoicingStatusRefundOwed,
    InvoiceStatusKind.refunded => l.invoicingStatusRefunded,
  };
}

/// A "To do" entry's icon, title and button, [month] naming the month to
/// invoice. #4059 — each button names the task it opens.
({IconData icon, String title, String button, bool alert}) todoWordsOf(
  AppLocalizations l,
  Todo todo,
  String month,
) => switch (todo.kind) {
  TodoKind.invoiceTheMonth => (
    icon: Icons.description_outlined,
    title: l.invoicingTodoMonth(month),
    button: l.invoicingTodoReviewMonth(month),
    alert: false,
  ),
  TodoKind.notIssued => (
    icon: Icons.event_busy_outlined,
    title: l.invoicingTodoNotIssued(todo.tally.count),
    button: l.notIssuedShow,
    alert: true,
  ),
  TodoKind.notThrough => (
    icon: Icons.sync_problem_outlined,
    title: l.invoicingTodoNotThrough(todo.tally.count),
    button: l.notIssuedShow,
    alert: true,
  ),
  TodoKind.shareReminders => (
    icon: Icons.notifications_outlined,
    title: l.invoicingTodoReminders,
    button: l.invoicingTodoShareReminders,
    alert: false,
  ),
  TodoKind.confirmPayments => (
    icon: Icons.payments_outlined,
    title: l.invoicingTodoConfirm,
    button: l.invoicingTodoConfirm,
    alert: false,
  ),
  TodoKind.matchPayments => (
    icon: Icons.link,
    title: l.invoicingTodoMatch,
    button: l.invoicingTodoMatch,
    alert: false,
  ),
  TodoKind.payOutRefunds => (
    icon: Icons.undo,
    title: l.invoicingTodoRefunds,
    button: l.invoicingTodoRefunds,
    alert: false,
  ),
  TodoKind.rejectedEInvoices => (
    icon: Icons.error_outline,
    title: l.invoicingTodoRejected(todo.tally.count),
    button: l.invoicingTodoFixRejected,
    alert: true,
  ),
  TodoKind.issueDrafts => (
    icon: Icons.edit_note_outlined,
    title: l.invoicingTodoDrafts,
    button: l.invoicingTodoDrafts,
    alert: false,
  ),
  TodoKind.keepOriginals => (
    icon: Icons.verified_outlined,
    title: l.invoicingTodoKeepOriginals(todo.tally.count),
    button: l.invoicingTodoKeep,
    alert: false,
  ),
};

/// Amounts per currency, said one after the other ("CHF 120.00 · EUR 40.00"):
/// never added across currencies. #4059 — a negative one is named for what
/// it is by [credit] ("credit 30.00"), never a bare minus.
String amountsOf(
  AppFormat format,
  Tally tally, {
  String Function(String amount)? credit,
}) => [
  for (final e in tally.byCurrency.entries)
    if (e.value < 0 && credit != null)
      credit(format.moneyIn(e.key).formatMinor(-e.value))
    else
      format.moneyIn(e.key).formatMinor(e.value),
].join(' · ');
