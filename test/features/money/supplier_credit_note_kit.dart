// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of a supplier's credit note share: forty bags ordered, five of them rejected and billed all the same, on a
// bill that is held for them and owes 793.43.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/supplier_credit_note.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase_bill_form_kit.dart';

/// Forty bags at 18.50 plus 5.5 %.
const noteBeans = PurchaseLine(
  lineNo: 1,
  description: 'Coffee beans',
  grossCents: 78070,
  netCents: 74000,
  taxCents: 4070,
  taxRatePercent: 5.5,
  recognitionKind: 'operating',
  serviceId: 'beans',
  quantity: 40,
  unit: 'bag',
);

/// The delivery, billed without a quantity.
const noteDelivery = PurchaseLine(lineNo: 2, description: 'Delivery', grossCents: 1273, netCents: 1273, taxCents: 0, taxRatePercent: 0);

/// A bill [id] of the supplier 's-1' that still owes [left] and is [state].
PurchaseDetail noteBill(
  String id, {
  int left = 79343,
  ObligationState state = ObligationState.held,
  List<PurchaseLine> lines = const [noteBeans, noteDelivery],
  List<BillCreditNote> notes = const [],
  CreditNoteRule? rule,
}) => PurchaseDetail(
  summary: PurchaseSummary.fromRow({
    'id': id, 'kind': 'bill', 'state': 'approved', 'currency': 'EUR', 'original_reference': 'F-$id', 'original_date': '2026-12-10',
    'gross_cents': 79343, 'supplier': {'id': 's-1', 'name': 'Agence Numa'}, 'supplier_id': 's-1',
  }),
  revision: 2,
  lines: lines,
  sources: const [],
  supplierName: 'Agence Numa',
  supplierNumber: '401',
  creditNotes: notes,
  creditNoteRule: rule,
  obligations: [
    PurchaseObligation(
      id: 'owed-$id',
      purchaseId: id,
      creditorKind: CreditorKind.supplier,
      creditorId: 's-1',
      amountCents: 79343,
      currency: 'EUR',
      state: state,
      remainingCents: left,
      paidCents: 79343 - left,
      appliedCents: 0,
      hold: state == ObligationState.held
          ? const ObligationHold(reason: ObligationHold.variance, expectedCents: 69584)
          : const ObligationHold(),
    ),
  ],
);

/// The purchases of a business with the [bills], which keep each credit note they are sent and the id it was sent under.
class NotePurchases extends BillPurchases {
  NotePurchases(this.bills);

  final List<PurchaseDetail> bills;
  final notes = <SupplierCreditNoteDraft>[];
  final requestIds = <String>[];

  /// Thrown by the next save, once.
  Exception? refuseSave;

  @override
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId) async => [for (final b in bills) b.listed];

  @override
  Future<PurchaseDetail> fetchDetail(String workspaceId, String purchaseId) async =>
      bills.where((b) => b.summary.id == purchaseId).firstOrNull ?? _noteAsRead(purchaseId);

  /// The saved note [id] as its page reads it: a draft of the bill it corrects.
  PurchaseDetail _noteAsRead(String id) {
    final note = notes[int.parse(id.split('-').last) - 1];
    return PurchaseDetail(
      summary: PurchaseSummary.fromRow({
        'id': id, 'kind': 'credit_note', 'state': 'draft', 'currency': 'EUR', 'original_reference': note.reference,
        'gross_cents': note.grossCents, 'supplier_id': 's-1',
      }),
      revision: 1,
      lines: const [],
      sources: const [],
      originalDocumentId: note.billId,
    );
  }

  @override
  Future<List<PayableRow>> fetchPayables(String workspaceId, {CreditorKind? kind}) async => [
    for (final b in bills)
      for (final o in b.obligations) PayableRow(obligation: o, purchase: b.summary),
  ];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) async {
    requestIds.add(requestId);
    if (refuseSave case final error?) {
      refuseSave = null;
      throw error;
    }
    notes.add(draft as SupplierCreditNoteDraft);
    return 'note-${notes.length}';
  }
}

/// The order of the beans, billed by 'bill-1' and accepted but for five bags.
BillOrders noteOrders() => BillOrders(
  [noteOrder],
  linked: noteOrder.id,
  bills: (_) async => OrderBills(
    order: noteOrder,
    receipts: const [],
    bills: [
      MatchBill(
        id: 'bill-1',
        reference: 'F-bill-1',
        approved: true,
        lines: [
          MatchBillLine(serviceId: 'beans', description: 'Coffee beans', quantity: ExactQuantity.parse('40'), unit: 'bag', netCents: 74000),
        ],
      ),
    ],
  ),
);

/// Forty bags ordered: 35 kept and five rejected.
final noteOrder = PurchaseOrder(
  id: 'PO-2026-0002',
  reference: 'PO-2026-0002',
  supplierId: 's-1',
  supplierName: 'Agence Numa',
  state: PurchaseOrderState.received,
  currency: 'EUR',
  revision: 1,
  lines: [
    PurchaseOrderLine(
      lineNo: 1,
      serviceId: 'beans',
      description: 'Coffee beans',
      quantity: 40,
      unit: 'bag',
      unitPriceCents: 1850,
      vatRatePercent: 5.5,
      receivedQuantity: ExactQuantity.parse('35'),
      rejectedQuantity: ExactQuantity.parse('5'),
    ),
  ],
);
