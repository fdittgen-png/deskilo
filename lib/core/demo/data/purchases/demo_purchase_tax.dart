// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's books take from a purchase: its day, what settled it, and the input VAT of the return. The rules are
// the app's own; the Demo only tells them what the server would have read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../demo_workspace_context.dart' show demoTaxReference;
import '../book_profile_repository.dart' show demoDayOf;
import '../demo_bank_domain.dart' show BankEntryToPost, vatInputSplit;
import '../demo_money.dart';
import '../event_repository.dart' show DemoConfirmedExpense;
import '../purchase_repository.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_tax_repository.dart';
import 'demo_purchases_domain.dart';

/// The id of the settlement a credit note [purchaseId] makes on the bill it is set against.
String demoCreditAllocationId(String purchaseId) => 'demo-credit-$purchaseId';

/// What the books take from [d], held in [b] and owed as [owed]: a bill is settled by what was paid or credited on it, a
/// credit note on the day it was applied, by the bill it was set against and by what the supplier owes for the rest. A
/// later use of that settles the later bill only.
PurchaseBooking demoBookingOf(DemoPurchaseBook b, PurchaseDetail d, List<PurchaseObligation> owed) {
  final credit = [
    if (d.summary.kind == PurchaseKind.creditNote)
      for (final r in b.payables)
        for (final a in r.obligation.allocations)
          if (a.id == demoCreditAllocationId(d.summary.id)) a,
  ];
  final owedHere = [
    for (final c in b.owedCredits)
      if (c.noteId == d.summary.id) c,
  ];
  final supplier = d.summary.supplierId;
  final country = (supplier == null ? null : b.supplierCountry?.call(supplier)) ?? '';
  final rule = vatTaxPointPolicy(country.trim().isEmpty ? b.country : country, reference: demoTaxReference()).standard;
  return PurchaseBooking(
    bookedOn: d.summary.originalDate ?? d.summary.receivedOn ?? b.approvedOn[d.summary.id],
    serviceTaxWaits: d.summary.kind != PurchaseKind.memberReceipt && rule == VatTaxPointRule.receipt,
    creditApplied: credit.isNotEmpty || owedHere.isNotEmpty,
    settlements: [
      for (final a in [...credit, for (final o in owed) ...o.allocations])
        if (a.paidOn case final day? when a.amountCents > 0 && !a.isReversal && !a.reversed)
          (day: DateTime(day.year, day.month, day.day), amountCents: a.amountCents),
      for (final c in owedHere) (day: c.day, amountCents: c.amountCents),
    ],
  );
}

/// Joins the money and the purchases of one space of the Demo, whose business is in [country]: they share one clock, the
/// return deducts the tax of the bills, and that tax can be stated afterwards.
void wireDemoInputVat(DemoMoney money, FakePurchaseRepository purchases, String country) {
  purchases
    ..clock = money.clock
    ..country = country
    ..taxes = DemoPurchaseTaxRepository(purchases, money);
  money.inputVat = () => demoInputVatOn(money) ? _inputVat(money, purchases) : const [];
}

/// Whether the space of [money] deducts VAT.
bool demoInputVatOn(DemoMoney money) => money.eventRepository?.inputVatOn?.call() ?? true;

/// The input VAT of the confirmed expenses and the approved bills of the space, as `vat_input_amounts` reads them.
Iterable<VatInputAmount> _inputVat(DemoMoney money, FakePurchaseRepository purchases) {
  final documents = purchases.approvedDocuments();
  final undone = {for (final e in money.bankEntries) ?e.undoesId};
  return vatInputAmountsOf(
    expenses: [
      // the costs booked from the bank with a rate, those that stand
      for (final e in money.bankEntries)
        if (e.undoesId == null && e.deductibleCents > 0 && !undone.contains(e.id)) _bankCost(e),
      for (final e in money.eventRepository?.confirmedExpenses() ?? const <DemoConfirmedExpense>[])
        _expense(e, documents),
    ],
    purchases: documents,
    functional: purchases.functionalCurrency,
    rates: purchases.fxRates,
  );
}

/// The cost [e] of a movement of the bank as an expense, with the share of its tax that is deductible.
VatExpense _bankCost(BankEntryToPost e) {
  final percent = (e.vatPercent ?? 0).toDouble();
  final tax = e.amountCents - vatInputSplit(e.amountCents, percent, 100).netCents;
  return (
    id: e.id,
    on: e.day,
    amountCents: e.amountCents,
    percent: percent,
    deductiblePct: tax == 0 ? 100 : 100 * e.deductibleCents / tax,
    asset: false,
    acquisition: false,
    receipt: const [],
  );
}

/// The expense [e] with the VAT it states and the lines of its receipt among [documents].
VatExpense _expense(DemoConfirmedExpense e, List<PurchaseDetail> documents) {
  final vat = e.payload['vat'] is Map ? (e.payload['vat'] as Map).cast<String, Object?>() : const <String, Object?>{};
  return (
    id: e.id,
    on: demoDayOf(e.decidedAt),
    amountCents: (e.payload['amount_cents'] as num? ?? 0).toInt(),
    percent: (vat['percent'] as num? ?? 0).toDouble(),
    deductiblePct: (vat['deductible_pct'] as num? ?? 100).toDouble(),
    asset: vat['asset'] == true,
    acquisition: vat['acquisition'] == true,
    receipt: [
      if (vat['source'] == 'lines')
        for (final d in documents)
          if (d.summary.kind == PurchaseKind.memberReceipt &&
              d.sources.any((s) => s.kind == 'expense_event' && s.role == 'origin' && s.id == e.id))
            ...d.lines,
    ],
  );
}
