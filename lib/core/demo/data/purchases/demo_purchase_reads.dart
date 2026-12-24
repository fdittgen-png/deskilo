// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the purchases as the space reads them: the list (a claim's receipt until a document stands for it), a
// detail with the obligations it gave rise to (a claim's receipt read as the server reads it: one line, its claim),
// and the payables of a kind.
import '../purchase_receipt_line.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchase_tax.dart';
import 'demo_purchases_domain.dart';
import 'demo_supplier_credits.dart';

class DemoPurchaseReads {
  DemoPurchaseReads(this._b);

  final DemoPurchaseBook _b;

  List<PurchaseSummary> purchases(String workspaceId) => !_b.holds(workspaceId)
      ? const []
      : [
          for (final p in _b.payables)
            if (_b.doc(p.purchase.id) < 0) p.purchase,
          for (final d in _b.held.reversed) d.listed,
        ];

  PurchaseDetail detail(String workspaceId, String purchaseId) {
    if (!_b.holds(workspaceId)) throw StateError('unknown purchase');
    for (final d in _b.held) {
      if (d.summary.id != purchaseId) continue;
      final owed = [
        for (final r in _b.payables)
          if (r.purchase.id == purchaseId) demoAsRead(_b, r.obligation),
      ];
      return demoWithObligations(d, owed, booking: demoBookingOf(_b, d, owed), credit: demoCreditOf(_b, d));
    }
    final row = _b.payables.firstWhere(
      (r) => r.purchase.id == purchaseId,
      orElse: () => throw StateError('unknown purchase'),
    );
    return PurchaseDetail(
      summary: row.purchase,
      revision: 1,
      lines: [claimReceiptLine(row, _b.claimRates[purchaseId])],
      sources: const [],
      obligations: [row.obligation],
    );
  }

  List<PayableRow> payables(String workspaceId, CreditorKind? kind) =>
      !_b.holds(workspaceId)
      ? const []
      : [
          for (final p in _b.payables)
            if (kind == null || p.obligation.creditorKind == kind)
              PayableRow(obligation: demoAsRead(_b, p.obligation), purchase: p.purchase),
        ];
}
