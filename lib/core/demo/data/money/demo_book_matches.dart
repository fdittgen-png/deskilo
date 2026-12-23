// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The matches of the demo as the books read them: with the parts in which a credit note was paid back, with what an
// invoice paid from a kept credit, and with one receipt per payment, as accounting_source_snapshot_v1 tells them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../features/money/domain/accounting_view.dart';
import '../book_profile_repository.dart' show demoDayOf;
import '../demo_money.dart';

/// Every match of [m] with the facts the books need beside its sum.
Map<String, InvoiceMatch> demoBookMatches(DemoMoney m) => matchesWithRefunds({
  for (final MapEntry(key: id, value: match) in m.invoiceMatchesStore.entries)
    id: match.copyWith(
      keptCreditCents: (m.invoiceMatchPaymentsStore[id] ?? [match])
          .where((p) => !p.pending && m.keptRefundCredits.contains(p.paymentLedgerId))
          .fold(0, (sum, p) => sum + p.paidCents),
      receipts: _receiptsOf(m, m.invoices.where((i) => i.id == id).firstOrNull, match),
    ),
}, m.creditNoteRefundsStore);

/// The payments of every invoice of [m] that has more than its match on record, each with its day and amount, as the tax
/// due on payment reads them.
Map<String, List<TaxPointPayment>> demoInvoiceInstalments(DemoMoney m) => {
  for (final MapEntry(key: id, value: rows) in m.invoiceMatchPaymentsStore.entries)
    id: [for (final p in rows) TaxPointPayment(p.matchedAt, p.paidCents)],
};

/// What the books of [m] count of [invoices], all of them when none are named: a grouping stands as the invoices it holds,
/// each with its share of every payment.
({
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
  Map<String, List<TaxPointPayment>> instalments,
})
demoBooksOf(DemoMoney m, [List<Invoice>? invoices]) {
  final issued = invoices ?? m.invoices;
  final matches = demoBookMatches(m);
  final view = accountingView(issued, matches);
  return (
    invoices: view.invoices,
    matches: view.matches,
    instalments: accountingInstalments(issued, matches, demoInvoiceInstalments(m)),
  );
}

/// The receipts behind [match] of [invoice], one per payment that brought money: what was paid from a credit of the
/// customer came in earlier. Null for one plain payment, a match that waits and a credit note, as on the server.
List<InvoiceReceipt>? _receiptsOf(DemoMoney m, Invoice? invoice, InvoiceMatch match) {
  if (invoice == null || match.pending || invoice.isVoided || invoice.totalCents < 0) return null;
  final told = [
    for (final p in m.invoiceMatchPaymentsStore[match.invoiceId] ?? const <InvoiceMatch>[])
      if (!p.pending) p,
  ]..sort((a, b) => a.matchedAt.compareTo(b.matchedAt));
  final rest = match.paidCents - told.fold<int>(0, (sum, p) => sum + p.paidCents);
  // What no payment explains comes first, on the day of the match.
  final payments = [if (rest > 0 || told.isEmpty) match.copyWith(paidCents: rest), ...told];
  bool moved(InvoiceMatch p) => !m.ledger.any(
    (e) => e.id == p.paymentLedgerId && e.kind == LedgerKind.credit && e.category == LedgerCategory.adjustment,
  );
  final grouped = invoice.kind == InvoiceKind.settlement;
  final shares = grouped
      ? groupingShares(invoice, [for (final p in payments) p.paidCents])
      : [for (final (n, p) in payments.indexed) (invoiceId: invoice.id, payment: n, cents: p.paidCents, over: 0)];
  if (payments.length == 1 && moved(payments.single) && shares.every((s) => s.over == 0)) return null;
  final parts = <String, int>{};
  final receipts = <InvoiceReceipt>[];
  for (final s in shares) {
    // A payment from a credit counts too, so the number of a payment never depends on the others.
    final part = parts.update(s.invoiceId, (n) => n + 1, ifAbsent: () => 1);
    final payment = payments[s.payment];
    if (!moved(payment)) continue;
    receipts.add(
      InvoiceReceipt(
        invoiceId: s.invoiceId,
        day: demoDayOf(payment.matchedAt),
        cents: s.cents + s.over,
        part: part,
      ),
    );
  }
  return receipts;
}
