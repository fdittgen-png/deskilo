// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill the app wrote that gives way to the supplier's invoice, in the Demo as in the server's purchase_bill_withdraw: a
// document with the bill's lines and the kind of a credit note, so that every sum counts it with the sign turned, which
// settles the whole payable.
import '../book_profile_repository.dart' show demoDayOf;
import '../purchase_exchange_rates.dart';
import '../purchase_maker_tracking.dart';
import 'demo_own_decisions.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchase_tax.dart';
import 'demo_purchases_domain.dart';

/// The withdrawals over the Demo's purchases.
mixin DemoBillWithdrawals on DemoPurchaseBook, DemoPurchaseExchangeRates, DemoPurchaseMakerTracking, DemoOwnDecisions {
  static const _another = 'another person must withdraw the bill for an invoice you captured';

  /// What was credited and paid of the payable of the bill [billId]; null when it has none.
  ({int creditedMinor, int paidMinor})? settledOf(String billId) {
    final at = supplierRow(billId);
    if (at < 0) return null;
    final o = payables[at].obligation;
    final credited = o.allocations
        .where((a) => a.isCredit)
        .fold(0, (sum, a) => a.isReversal ? sum - a.amountCents : sum + a.amountCents);
    return (creditedMinor: credited, paidMinor: o.paidCents + o.appliedCents - credited);
  }

  /// The withdrawal of the bill [billId] for an invoice the actor captured or sent; null for somebody else's invoice.
  DemoOwnStep? _step(String billId, String invoiceId) {
    if (!isDemoMaker(invoiceId)) return null;
    final bill = held[doc(billId)];
    return (
      right: approveExpensesRight,
      also: null,
      amountCents: inOurCurrency(billId, bill.grossCents, bill.summary.currency),
    );
  }

  /// Refuses when somebody else has to withdraw the bill [billId] in favour of [invoiceId]; writes nothing.
  Future<void> requireWithdrawal(String workspaceId, String billId, {required String invoiceId}) =>
      requireOwn(workspaceId, _step(billId, invoiceId), message: _another);

  /// Withdraws the approved bill [billId], of which nothing is paid or credited, in favour of [invoiceId]; recorded when it
  /// was decided alone.
  Future<void> withdrawBill(String workspaceId, String billId, {required String invoiceId}) {
    final bill = held[doc(billId)];
    final today = demoDayOf(clock());
    final by = PurchaseWithdrawal(
      id: 'demo-withdrawal-$billId',
      billId: billId,
      invoiceId: invoiceId,
      invoiceReference: held[doc(invoiceId)].summary.reference,
      date: today,
    );
    final turned = _turned(bill, by, today);
    return decideOwn(
      workspaceId,
      _step(billId, invoiceId),
      message: _another,
      record: () => recordOf(turned, SoleDecisionKind.billWithdrawn),
      act: () => _write(bill, turned, by, today),
    );
  }

  /// The document that turns [bill] round, dated [today] so that no earlier period changes.
  PurchaseDetail _turned(PurchaseDetail bill, PurchaseWithdrawal by, DateTime today) => PurchaseDetail(
    summary: PurchaseSummary(
      id: by.id,
      kind: PurchaseKind.creditNote,
      state: PurchaseState.approved,
      category: bill.summary.category,
      categoryId: bill.summary.categoryId,
      // the number of the invoice is what the books and the lists name the withdrawal by
      reference: by.invoiceReference,
      currency: bill.summary.currency,
      grossCents: bill.grossCents,
      supplierId: bill.summary.supplierId,
      receivedOn: today,
      originalDate: today,
      withdrawal: by,
    ),
    revision: 1,
    lines: bill.lines,
    sources: const [],
    supplierName: bill.supplierName,
    supplierNumber: bill.supplierNumber,
    originalDocumentId: bill.summary.id,
  );

  /// Keeps [turned], marks [bill] as withdrawn, and settles its payable whole.
  void _write(PurchaseDetail bill, PurchaseDetail turned, PurchaseWithdrawal by, DateTime today) {
    held[doc(by.billId)] = demoWithdrawn(bill, by);
    held.add(turned);
    approvedOn[by.id] = today;
    billMaker[by.id] = actor();
    billDecider[by.id] = actor();
    if (exchangeRates[by.billId] case final rate?) exchangeRates[by.id] = rate;
    if (rateRecorder[by.billId] case final recorder?) rateRecorder[by.id] = recorder;
    final at = supplierRow(by.billId);
    final row = payables[at];
    final o = row.obligation;
    payables[at] = PayableRow(
      obligation: demoRestate(
        o,
        paid: o.amountCents,
        withdrawal: by,
        allocations: [
          ...o.allocations,
          SettlementAllocation(
            id: demoCreditAllocationId(by.id),
            isReversal: false,
            isCredit: true,
            amountCents: o.amountCents,
            method: 'credit',
            reference: by.invoiceReference,
            paidOn: today,
          ),
        ],
      ),
      purchase: row.purchase.withWithdrawal(by),
    );
  }
}
