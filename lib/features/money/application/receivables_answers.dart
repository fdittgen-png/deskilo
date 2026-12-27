// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 Design 2 — the answers the invoicing home draws from [Receivable]s:
// what is owed and in which state (the owed card), the month's two figures,
// "To do", and one line per customer. Pure functions; money is never added
// across currencies.
import 'package:meta/meta.dart';

import '../../../core/text/collation.dart';
import '../domain/billing_run_overview.dart' show RunsToLookAt;
import 'receivables.dart';

/// The three states of what is owed (Design 2's owed card and its filter).
enum OwedBucket {
  /// Outstanding, not late, nothing on its way.
  notYetDue,

  /// Money that is probably in and not yet closed: a declared payment, a
  /// payment to match, a match waiting for its second approval.
  toConfirm,

  /// Late (#3285), nothing on its way.
  overdue,
}

/// The bucket of [r] on [today]; null when nothing is owed on it. Money on
/// its way goes to [OwedBucket.toConfirm] whatever the due date.
OwedBucket? owedBucketOf(Receivable r, DateTime today) {
  if (!r.isOutstanding) return null;
  if (r.paymentPending) return OwedBucket.toConfirm;
  return r.isLateOn(today) ? OwedBucket.overdue : OwedBucket.notYetDue;
}

/// What is owed in one currency: the total and each bucket's share.
@immutable
class OwedInCurrency {
  const OwedInCurrency(this.currency, this.buckets, {this.unknown = 0});

  final String currency;

  /// Each bucket with what it holds; a bucket with nothing is absent.
  final Map<OwedBucket, ({int count, int minor})> buckets;

  /// #4959 -- how many of its invoices owe an amount not known: counted in [buckets], not in their amounts.
  final int unknown;

  int get totalMinor => buckets.values.fold(0, (sum, b) => sum + b.minor);
}

/// What [invoices] owe on [today], one entry per currency (by currency
/// code), never summed across currencies.
List<OwedInCurrency> owedOf(Iterable<Receivable> invoices, DateTime today) {
  final byCurrency = <String, Map<OwedBucket, ({int count, int minor})>>{};
  final unknown = <String, int>{};
  for (final r in invoices) {
    final bucket = owedBucketOf(r, today);
    if (bucket == null) continue;
    if (r.amountUnknown) unknown[r.currency] = (unknown[r.currency] ?? 0) + 1;
    final buckets = byCurrency[r.currency] ??= {};
    final b = buckets[bucket] ?? (count: 0, minor: 0);
    buckets[bucket] = (count: b.count + 1, minor: b.minor + r.openMinor);
  }
  final codes = byCurrency.keys.toList()..sort();
  return [for (final c in codes) OwedInCurrency(c, byCurrency[c]!, unknown: unknown[c] ?? 0)];
}

/// The month's two figures: what was invoiced and what was received.
typedef MonthFigures = ({Tally invoiced, Tally received});

/// One payment received: the money a match consumed, dated by the match
/// (the rows the collected figure sums, `workspace_recorded_payments_v1`).
/// An invoice's own payment lines are netted at issue and carry no date.
typedef ReceivedPayment = ({String currency, int minor, DateTime on});

/// [today]'s calendar month: invoiced = every invoice issued in it, at its
/// total (not a draft, a cancelled invoice, a source regrouped into a
/// settlement — the settlement carries it), a credit note below zero, so what
/// was given back is not counted as invoiced; received = every
/// payment of [received] dated in it, partial payments included. Per
/// currency, never summed across currencies.
MonthFigures monthOf(
  Iterable<Receivable> invoices,
  DateTime today, {
  Iterable<ReceivedPayment> received = const [],
}) {
  bool inMonth(DateTime d) => d.year == today.year && d.month == today.month;
  var invoiced = Tally.empty;
  for (final r in invoices) {
    final counts = switch (r.stage) {
      ReceivableStage.open ||
      ReceivableStage.partlyPaid ||
      ReceivableStage.paid ||
      ReceivableStage.credited ||
      ReceivableStage.refundOwed ||
      ReceivableStage.takenOff ||
      ReceivableStage.refunded => true,
      ReceivableStage.draft || ReceivableStage.cancelled || ReceivableStage.regrouped => false,
    };
    if (counts && inMonth(r.issuedOn)) {
      invoiced = invoiced.plus(r.currency, r.totalMinor);
    }
  }
  var money = Tally.empty;
  for (final p in received) {
    if (inMonth(p.on)) money = money.plus(p.currency, p.minor);
  }
  return (invoiced: invoiced, received: money);
}

/// What "To do" can ask for, in its order (#3587's final design).
enum TodoKind {
  invoiceTheMonth,

  /// What the runs could not issue by themselves and the month does not count: opens the list with the reasons.
  notIssued,

  /// The planned expenses and the runs that did not go through: opens the same list.
  notThrough,

  /// Only when reminders are shared by hand: the queue.
  shareReminders,
  confirmPayments,
  matchPayments,
  payOutRefunds,
  rejectedEInvoices,
  issueDrafts,

  /// #3853 — invoices whose original is not kept yet: kept in one action.
  keepOriginals,
}

/// One entry of "To do": what to do, for how many, and the money at stake.
/// #4860 — [credits] holds what the business will owe back: the months to
/// invoice whose total is negative, each a credit note, counted apart and
/// never netted against the invoices in [tally]; empty for every other kind.
typedef Todo = ({TodoKind kind, Tally tally, Tally credits});

/// The "To do" entry [r] counts in, in [mode], or null: the one predicate
/// that both counts an entry and selects the list it opens. A hold stops
/// the reminders only: a payment declared on a held invoice is still
/// confirmed. A customer in [holdsUnassigned] holds money received and not
/// assigned (`holdsUnassignedMoney`): their open invoices are matched first
/// and never reminded.
TodoKind? todoKindOf(
  Receivable r,
  ReminderMode mode, {
  Set<String> holdsUnassigned = const {},
}) {
  switch (r.stage) {
    case ReceivableStage.draft:
      return TodoKind.issueDrafts;
    case ReceivableStage.refundOwed:
      // A refund that waits for its approval is recorded: it is not paid out a second time.
      return r.openMinor > 0 && !r.awaitingSecondApproval ? TodoKind.payOutRefunds : null;
    case ReceivableStage.open || ReceivableStage.partlyPaid:
      break;
    case _:
      return null;
  }
  if (r.eInvoiceRejected) return TodoKind.rejectedEInvoices;
  if (r.paymentDeclared) return TodoKind.confirmPayments;
  if (r.paymentToMatch || holdsUnassigned.contains(r.customerId)) {
    return TodoKind.matchPayments;
  }
  if (reminderToShare(r, mode)) return TodoKind.shareReminders;
  return null;
}

/// "To do" of [invoices] and [toInvoice] in [mode]: invoice the month, share
/// reminders by hand, confirm payments, match payments, pay out refunds,
/// rejected e-invoices, drafts — each present only when it
/// has something to do. No age threshold decides an entry; a customer whose
/// every reminder was sent is not one (their line says it).
List<Todo> todoOf(
  Iterable<Receivable> invoices, {
  Iterable<ToInvoice> toInvoice = const [],
  required ReminderMode mode,
  Set<String> holdsUnassigned = const {},
  int originalsToKeep = 0,
  RunsToLookAt runs = (notIssued: 0, notThrough: 0),
}) {
  final tallies = {for (final k in TodoKind.values) k: Tally.empty};
  // #3853 — the originals are not about money: a count alone
  tallies[TodoKind.keepOriginals] = Tally(originalsToKeep, const {});
  tallies[TodoKind.notIssued] = Tally(runs.notIssued, const {});
  tallies[TodoKind.notThrough] = Tally(runs.notThrough, const {});
  // #4860 — a month that nets negative is a credit note: never netted
  // against the months that are invoices.
  var credits = Tally.empty;
  for (final t in toInvoice) {
    if (t.amountMinor < 0) {
      credits = credits.plus(t.currency, -t.amountMinor);
    } else {
      tallies[TodoKind.invoiceTheMonth] = tallies[TodoKind.invoiceTheMonth]!
          .plus(t.currency, t.amountMinor);
    }
  }
  for (final r in invoices) {
    final kind = todoKindOf(r, mode, holdsUnassigned: holdsUnassigned);
    if (kind != null) {
      tallies[kind] = tallies[kind]!.plus(r.currency, r.openMinor);
    }
  }
  Tally creditsOf(TodoKind k) =>
      k == TodoKind.invoiceTheMonth ? credits : Tally.empty;
  return [
    for (final k in TodoKind.values)
      if (tallies[k]!.count + creditsOf(k).count > 0)
        (kind: k, tally: tallies[k]!, credits: creditsOf(k)),
  ];
}

/// One customer's line of the list (the list is by customer).
@immutable
class CustomerLine {
  const CustomerLine({
    required this.customerId,
    required this.customerName,
    required this.invoices,
    required this.owes,
    required this.daysLate,
    required this.remindersToShare,
    required this.declared,
    required this.toMatch,
    required this.onHold,
    required this.everyReminderSent,
  });

  final String customerId;
  final String customerName;

  /// The customer's invoices in the list, oldest due first.
  final List<Receivable> invoices;

  /// What they owe, per currency, below zero where the business owes them;
  /// never summed across currencies.
  final Tally owes;

  /// Days the most late invoice is late (1 on the day after the due day);
  /// null when none is late.
  final int? daysLate;
  final int remindersToShare;
  final int declared;
  final int toMatch;

  /// One of their invoices is on hold.
  final bool onHold;

  /// A late invoice of theirs has had every reminder ("every reminder sent").
  final bool everyReminderSent;

  /// The line's one action: share a reminder, else confirm, else match;
  /// null when nothing waits on the business.
  InvoiceAction? get action => remindersToShare > 0
      ? InvoiceAction.shareReminder
      : declared > 0
      ? InvoiceAction.confirmPayment
      : toMatch > 0
      ? InvoiceAction.match
      : null;
}

/// [invoices] (the list's current selection) as one line per customer on
/// [today] in [mode]: late customers first — among them those whose every
/// reminder was sent — the most late first, then the larger amount when both
/// owe in one same currency, then by name. A customer in [holdsUnassigned]
/// is offered Match, never a reminder.
List<CustomerLine> customerRowsOf(
  Iterable<Receivable> invoices, {
  required DateTime today,
  required ReminderMode mode,
  Set<String> holdsUnassigned = const {},
}) {
  final byCustomer = <String, List<Receivable>>{};
  for (final r in invoices) {
    (byCustomer[r.customerId] ??= []).add(r);
  }
  final rows = [
    for (final MapEntry(key: id, value: rs) in byCustomer.entries)
      _rowOf(id, rs, today, mode, holdsUnassigned),
  ];
  return rows..sort(_byUrgency);
}

int _byUrgency(CustomerLine a, CustomerLine b) {
  final aLate = a.daysLate != null;
  final bLate = b.daysLate != null;
  if (aLate != bLate) return aLate ? -1 : 1;
  if (a.everyReminderSent != b.everyReminderSent) {
    return a.everyReminderSent ? -1 : 1;
  }
  final byLate = (b.daysLate ?? -1).compareTo(a.daysLate ?? -1);
  if (byLate != 0) return byLate;
  final ca = a.owes.byCurrency;
  final cb = b.owes.byCurrency;
  if (ca.length == 1 && cb.length == 1 && ca.keys.first == cb.keys.first) {
    final byAmount = cb.values.first.compareTo(ca.values.first);
    if (byAmount != 0) return byAmount;
  }
  return compareNames(a.customerName, b.customerName);
}

CustomerLine _rowOf(
  String id,
  List<Receivable> rs,
  DateTime today,
  ReminderMode mode,
  Set<String> holdsUnassigned,
) {
  int dueKey(Receivable r) => r.dueOn?.millisecondsSinceEpoch ?? 0;
  rs.sort((a, b) => dueKey(a).compareTo(dueKey(b)));
  var owes = Tally.empty;
  int? daysLate;
  for (final r in rs) {
    owes = owes.plus(r.currency, r.signedOpenMinor);
    if (owedBucketOf(r, today) == OwedBucket.overdue) {
      final days = -r.daysToDue(today)!;
      if (daysLate == null || days > daysLate) daysLate = days;
    }
  }
  int count(TodoKind kind) => rs
      .where(
        (r) =>
            todoKindOf(r, mode, holdsUnassigned: holdsUnassigned) == kind,
      )
      .length;
  return CustomerLine(
    customerId: id,
    customerName: rs.first.customerName,
    invoices: List.unmodifiable(rs),
    owes: owes,
    daysLate: daysLate,
    remindersToShare: count(TodoKind.shareReminders),
    declared: count(TodoKind.confirmPayments),
    toMatch: count(TodoKind.matchPayments),
    onHold: rs.any((r) => r.onHold),
    everyReminderSent: rs.any((r) => r.remindersExhausted && r.isLateOn(today)),
  );
}
