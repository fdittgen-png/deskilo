// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The history of a customer: one step with its day for each invoice, credit note, reminder and payment, in the order of
// the days. What was not read one by one is told as far as the invoice itself says it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/foundation.dart';

import '../domain/invoice_steps.dart';
import 'payment_candidates.dart';
import 'receivables.dart';

/// What a step of the history is. On one day they stand in this order: an invoice is issued before it is paid.
enum CustomerStepKind {
  /// An invoice was issued.
  issued,

  /// A credit note was issued.
  creditNote,

  /// Reminders were sent and their days were not read: [CustomerStep.count] of them.
  remindersUndated,

  /// One reminder was sent; [CustomerStep.count] says which.
  reminder,

  /// The customer said they paid.
  declared,

  /// A payment on an invoice that left a rest.
  payment,

  /// The payment after which nothing was left.
  paymentLast,

  /// An invoice was paid and its payments were not read.
  paid,

  /// The part of a payment no invoice has taken.
  paymentFree,
}

/// One step of the history.
@immutable
class CustomerStep {
  const CustomerStep(this.kind, this.on, {this.number = '', this.currency = '', this.cents = 0, this.count = 0});

  /// What happened.
  final CustomerStepKind kind;

  /// Its day; for reminders whose days were not read, the day the invoice was due.
  final DateTime on;

  /// The number of the invoice or the credit note; '' for a payment assigned to none.
  final String number;

  /// The currency of [cents].
  final String currency;

  /// The amount of a payment or a credit note.
  final int cents;

  /// Which reminder it was, or how many there were.
  final int count;
}

/// The steps of one customer with the documents [mine]. [steps] is null while the payments and the reminders are not
/// read. [free] are their payments with something left, in [ledgerCurrency]; [dayOf] gives the day of an instant at
/// the business.
List<CustomerStep> customerStepsOf(
  List<Receivable> mine, {
  required InvoiceSteps? steps,
  List<PaymentLeft> free = const [],
  String ledgerCurrency = '',
  DateTime Function(DateTime instant)? dayOf,
}) {
  final all = [
    for (final r in mine) ..._stepsOf(r, steps, dayOf),
    for (final p in free)
      if (p.entry.category == LedgerCategory.payment && p.leftCents > 0)
        CustomerStep(CustomerStepKind.paymentFree, p.entry.on, cents: p.leftCents, currency: ledgerCurrency),
  ];
  DateTime day(CustomerStep s) => DateTime.utc(s.on.year, s.on.month, s.on.day);
  final order = [for (final (i, s) in all.indexed) (i, s)]
    ..sort((a, b) {
      final byDay = day(a.$2).compareTo(day(b.$2));
      if (byDay != 0) return byDay;
      final byKind = a.$2.kind.index.compareTo(b.$2.kind.index);
      return byKind != 0 ? byKind : a.$1.compareTo(b.$1);
    });
  return [for (final (_, s) in order) s];
}

/// The steps of the document [r].
Iterable<CustomerStep> _stepsOf(Receivable r, InvoiceSteps? steps, DateTime Function(DateTime instant)? dayOf) sync* {
  CustomerStep step(CustomerStepKind kind, DateTime on, {int cents = 0, int count = 0}) =>
      CustomerStep(kind, on, number: r.number, currency: r.currency, cents: cents, count: count);
  if (r.isCreditNote) {
    yield step(CustomerStepKind.creditNote, r.issuedOn, cents: r.totalMinor);
    return;
  }
  yield step(CustomerStepKind.issued, r.issuedOn);
  final reminders = steps?.reminders[r.invoiceId] ?? const <DateTime>[];
  for (final (i, at) in reminders.indexed) {
    yield step(CustomerStepKind.reminder, dayOf?.call(at) ?? at, count: i + 1);
  }
  if (reminders.isEmpty && r.remindersSent > 0) {
    yield step(CustomerStepKind.remindersUndated, r.dueOn ?? r.issuedOn, count: r.remindersSent);
  }
  if (r.paymentDeclared && r.declaredOn != null) yield step(CustomerStepKind.declared, r.declaredOn!);
  final payments = [...?steps?.payments[r.invoiceId]]..sort((a, b) => a.on.compareTo(b.on));
  for (final (i, p) in payments.indexed) {
    final last = r.paidOn != null && i == payments.length - 1;
    yield step(last ? CustomerStepKind.paymentLast : CustomerStepKind.payment, p.on, cents: p.cents);
  }
  if (payments.isEmpty && r.paidOn != null) yield step(CustomerStepKind.paid, r.paidOn!);
}
