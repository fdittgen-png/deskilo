// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../features/money/domain/purchase.dart';
import 'purchases/demo_purchase_book.dart';

/// A claim's receipt as the server reads it: one line, its claim, an
/// operating cost of the space (#3794: what a member pays out of pocket for
/// it is spent, not kept).
PurchaseLine claimReceiptLine(PayableRow row, double? rate) {
  final gross = row.purchase.grossCents;
  if (rate == null) {
    return PurchaseLine(
      lineNo: 1,
      description: row.purchase.category,
      grossCents: gross,
      recognitionKind: 'operating',
    );
  }
  final split = vatSplit(gross, rate);
  return PurchaseLine(
    lineNo: 1,
    description: row.purchase.category,
    grossCents: gross,
    netCents: split.netCents,
    taxCents: split.vatCents,
    taxRatePercent: rate,
    recoverableTaxCents: split.vatCents,
    recognitionKind: 'operating',
  );
}

/// A draft as the server stores it under [id]: its lines numbered from 1,
/// the next revision, a draft of its kind. A draft that names no currency is
/// in the one of the space, which [b] knows. A bill keeps its supplier, whom
/// it is owed to once approved, and the name [b] has for them. A draft
/// [filedUnder] a resolved category keeps its id and the text the server
/// keeps for it; without one, a bill keeps the id it names and a receipt its own text. An edit of the draft [held] keeps its
/// evidence. A supplier's credit note keeps the bill it [corrects] and that bill's supplier.
PurchaseDetail demoDraftDetail(
  DemoPurchaseBook b,
  String id,
  PurchaseDraft draft, {
  ({String id, String filed})? filedUnder,
  PurchaseDetail? held,
  PurchaseDetail? corrects,
}) {
  final (named, supplierId) = switch (draft) {
    PurchaseBillDraft(:final currency, :final supplierId) ||
    SupplierCreditNoteDraft(:final currency, :final supplierId) => (currency ?? '', supplierId),
    _ => ('', null),
  };
  return PurchaseDetail(
    summary: PurchaseSummary(
      id: id,
      kind: draft.kind,
      state: PurchaseState.draft,
      category: filedUnder?.filed ?? draft.category,
      reference: draft.reference,
      currency: named.isEmpty ? b.functionalCurrency : named,
      grossCents: draft.lines.fold(0, (sum, l) => sum + l.grossCents),
      receivedOn: draft is PurchaseBillDraft ? draft.receivedOn : draft.originalDate,
      originalDate: draft.originalDate,
      supplierId: supplierId,
      categoryId: filedUnder?.id ?? (draft is PurchaseBillDraft ? draft.categoryId : null),
    ),
    revision: draft.expectedRevision + 1,
    lines: [
      for (final (i, l) in draft.lines.indexed) l.toLine(i + 1),
    ],
    sources: held?.sources ?? const [],
    dueOn: draft.dueOn,
    supplierName: corrects?.supplierName ?? (supplierId == null ? null : b.supplierName?.call(supplierId)),
    supplierNumber: corrects?.supplierNumber,
    originalDocumentId: corrects?.summary.id,
  );
}
