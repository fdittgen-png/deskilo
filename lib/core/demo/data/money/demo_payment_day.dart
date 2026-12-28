// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../demo_workspace_context.dart' show demoTaxReference;
import '../demo_money.dart';

/// Whether nothing more may be dated on [day], as the server's `payment_day_closed`: its books are closed, or its VAT return
/// is filed.
bool _paymentDayClosed(DemoMoney m, DateTime day) =>
    (m.booksClosedOn?.call(day) ?? false) ||
    m.filedPeriods.any((p) => !_dayOf(day).isBefore(_dayOf(p.start)) && !_dayOf(day).isAfter(_dayOf(p.end)));

/// The moment from which [payment] counts on [invoice], as the server's `invoice_payment_day`: noon of the day the money
/// came, never before the invoice; now where that is today, where that day is closed, and for a credit, which is no money that
/// came. The money of a deposit counts on its own day, also before the document: [ofOrder] says it of the deposit invoice of an
/// order, which is made from the money that came.
DateTime demoPaymentDay(DemoMoney m, Invoice invoice, LedgerEntry payment, {bool ofOrder = false}) {
  final now = m.clock();
  final came = payment.occurredOn;
  if (came == null || payment.category != LedgerCategory.payment) return now;
  final deposit = ofOrder || _isAskedDeposit(invoice);
  final issued = _dayOf(invoice.issuedAt);
  final day = !deposit && _dayOf(came).isBefore(issued) ? issued : _dayOf(came);
  if (!day.isBefore(_dayOf(now)) || _paymentDayClosed(m, day)) return now;
  final noon = DateTime(day.year, day.month, day.day, 12);
  // on the day of the invoice itself, but after it: a statement shows the invoice first
  return !deposit && day == issued && !noon.isAfter(invoice.issuedAt)
      ? invoice.issuedAt.add(const Duration(microseconds: 1))
      : noon;
}

/// From when [payment] counts on [invoice] when it is entered now: one that waits for a second person gets its day with its
/// approval.
DateTime demoEnteredPaymentDay(DemoMoney m, Invoice invoice, LedgerEntry payment) =>
    m.matchPolicyConfigured ? m.clock() : demoPaymentDay(m, invoice, payment);

/// The later of the day a match has and the day of a further payment: the match of an invoice keeps the day of its last payment, also
/// when an earlier one is entered after it.
DateTime demoLastPaymentDay(DateTime matched, DateTime further) => DateTime.fromMicrosecondsSinceEpoch(
  max(matched.microsecondsSinceEpoch, further.microsecondsSinceEpoch),
  isUtc: matched.isUtc,
);

/// Whether [invoice] asks for a deposit in a country that dates the VAT of one by its money.
bool _isAskedDeposit(Invoice invoice) {
  final country = invoice.legalSnapshot?['seller_country'];
  if (country is! String || !invoice.lines.any((l) => l.asksDeposit)) return false;
  return demoTaxReference().depositVatOnReceipt(country);
}

/// The calendar day of [at], without its time of day and its time zone.
DateTime _dayOf(DateTime at) => DateTime.utc(at.year, at.month, at.day);
