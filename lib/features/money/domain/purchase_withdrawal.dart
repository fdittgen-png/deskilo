// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'purchase.dart';

/// What withdrew a bill the app wrote: a document of the app's own that turns the bill round, because the supplier's invoice
/// took its place. The bill and the document that withdraws it both carry it.
class PurchaseWithdrawal {
  const PurchaseWithdrawal({
    required this.id,
    required this.billId,
    required this.invoiceId,
    this.invoiceReference = '',
    this.date,
  });

  /// The answer of the server beside a document or a payable.
  factory PurchaseWithdrawal.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase withdrawal');
    return PurchaseWithdrawal(
      id: r.string('id'),
      billId: r.string('bill_id'),
      invoiceId: r.string('invoice_id'),
      invoiceReference: r.stringOr('invoice_reference'),
      date: DateTime.tryParse(r.stringOr('date')),
    );
  }

  /// The withdrawal [r] tells of: named beside the document, or the table row of the withdrawing document itself, which
  /// carries the invoice's number as its own. Null for every other purchase.
  static PurchaseWithdrawal? ofDocument(JsonReader r) {
    if (r.objectOrNull('withdrawal') != null) return PurchaseWithdrawal.fromJson(r.raw('withdrawal'));
    final invoice = r.stringOrNull('gives_way_to');
    final bill = r.stringOrNull('original_document_id');
    if (invoice == null || bill == null) return null;
    return PurchaseWithdrawal(
      id: r.string('id'),
      billId: bill,
      invoiceId: invoice,
      invoiceReference: r.stringOr('original_reference'),
      date: DateTime.tryParse(r.stringOr('original_date')),
    );
  }

  /// The document that withdraws the bill.
  final String id;

  /// The bill that was withdrawn.
  final String billId;

  /// The invoice that took the place of the bill, and its number ('' when it has none).
  final String invoiceId;
  final String invoiceReference;

  /// The day of the exchange, on which the books turn the bill round.
  final DateTime? date;
}

/// [purchases] with every withdrawn bill marked: a table row knows only of the withdrawal it is itself, so the bill is told
/// by the document in the same list that withdraws it.
List<PurchaseSummary> purchasesWithWithdrawals(List<PurchaseSummary> purchases) {
  final byBill = {
    for (final p in purchases)
      if (p.withdrawal case final w? when p.withdraws) w.billId: w,
  };
  if (byBill.isEmpty) return purchases;
  return [
    for (final p in purchases)
      if (byBill[p.id] case final w?) p.withWithdrawal(w) else p,
  ];
}
