// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3285 -- ONE rule for when an invoice is due and whether it is overdue, read
// by the register, the journey, Me's summary and the banner: the due date
// frozen on the invoice wins; an invoice from before it was frozen keeps the
// date its document always printed (issue date + the term). Days are CALENDAR
// days (a clock change moves nothing). A day has one of three answers: before
// the term, due today, late. The due day itself is not late; the day after it
// is the first late one, as the server rules it (`invoice_dunning_state_core`).
// A changed current term never rewrites an issued obligation.
import '../../../core/time/calendar_days.dart';

/// Where a day stands against a due day.
enum DueState { beforeTerm, dueToday, late }

/// The state of a day that has [daysToTerm] days left to the due day: the one
/// comparison every reader of a due day goes through.
DueState dueStateOf(int daysToTerm) => daysToTerm > 0
    ? DueState.beforeTerm
    : daysToTerm == 0
    ? DueState.dueToday
    : DueState.late;

/// When an invoice falls due, as of a day.
class InvoiceDue {
  const InvoiceDue({required this.dueOn, required this.daysToTerm});

  /// The calendar date the payment is due.
  final DateTime dueOn;

  /// Days until the due date (positive), 0 on it, past it (negative).
  final int daysToTerm;

  /// The due day itself: to be paid today, not late.
  bool get dueToday => dueStateOf(daysToTerm) == DueState.dueToday;

  /// Every day after the due day.
  bool get overdue => dueStateOf(daysToTerm) == DueState.late;
}

/// The due date and the days to it, as of [now]. [dueOn] is the frozen date
/// (null on an invoice issued before 0331); [termDays] is only its fallback.
InvoiceDue invoiceDue({
  required DateTime? dueOn,
  required DateTime issuedAt,
  required int termDays,
  required DateTime now,
}) {
  final fixed = dueOn;
  return InvoiceDue(
    dueOn: fixed ?? addCalendarDays(issuedAt, termDays),
    daysToTerm: fixed != null
        ? calendarDaysBetween(now, fixed)
        : termDays - calendarDaysBetween(issuedAt, now),
  );
}

/// #4418 -- whether an invoice's due date ([basis], `invoice_maturities.basis`) is one nobody agreed to: set, and not the
/// document's own term.
bool maturityNeedsReview(String? basis) => basis != null && basis != _documentTerm;
const _documentTerm = 'document_term';

/// Where the day [now] stands against a frozen [dueOn].
DueState dueStateOn(DateTime dueOn, DateTime now) =>
    dueStateOf(calendarDaysBetween(now, dueOn));

/// Whether a frozen [dueOn] has passed by [now] (the due day is not late).
bool isOverdueOn(DateTime dueOn, DateTime now) =>
    dueStateOn(dueOn, now) == DueState.late;
