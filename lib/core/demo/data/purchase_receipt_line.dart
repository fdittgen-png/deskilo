// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../features/money/domain/purchase.dart';
import '../../../features/money/domain/supplier_credit_note.dart';
import 'floor_plan_repository.dart';
import 'workspace_repository.dart';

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
/// the next revision, a draft of its kind. A bill names its currency when it
/// is not the space's; otherwise the demonstration names none. A bill keeps
/// its supplier, whom it is owed to once approved, in the space's own
/// currency when it names none (#4051). A draft [filedUnder] a resolved category keeps its id and the text the server
/// keeps for it; without one, a bill keeps the id it names and a receipt its own text. An edit of the draft [held] keeps its
/// evidence. A supplier's credit note keeps the bill it [corrects] and that bill's supplier.
PurchaseDetail demoDraftDetail(
  String id,
  PurchaseDraft draft, {
  ({String id, String filed})? filedUnder,
  PurchaseDetail? held,
  PurchaseDetail? corrects,
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: draft.kind,
    state: PurchaseState.draft,
    category: filedUnder?.filed ?? draft.category,
    reference: draft.reference,
    currency: switch (draft) {
      PurchaseBillDraft(:final currency) || SupplierCreditNoteDraft(:final currency) => currency ?? '',
      _ => '',
    },
    grossCents: draft.lines.fold(0, (sum, l) => sum + l.grossCents),
    receivedOn: draft.originalDate,
    originalDate: draft.originalDate,
    supplierId: switch (draft) {
      PurchaseBillDraft(:final supplierId) || SupplierCreditNoteDraft(:final supplierId) => supplierId,
      _ => null,
    },
    categoryId: filedUnder?.id ?? (draft is PurchaseBillDraft ? draft.categoryId : null),
  ),
  revision: draft.expectedRevision + 1,
  lines: [
    for (final (i, l) in draft.lines.indexed) l.toLine(i + 1),
  ],
  sources: held?.sources ?? const [],
  dueOn: draft.dueOn,
  supplierName: corrects?.supplierName,
  supplierNumber: corrects?.supplierNumber,
  originalDocumentId: corrects?.summary.id,
);

/// #2573 — the places of [workspaceId] in the demonstration, read from its
/// own sites and plan: the sites first, each level followed by its offices.
List<PurchasePlace> demoPurchasePlaces(
  FakeWorkspaceRepository workspaces,
  FakeFloorPlanRepository plan,
  String workspaceId,
) => [
  for (final s in workspaces.sites)
    if (s.workspaceId == workspaceId)
      PurchasePlace(kind: 'site', id: s.id, name: s.name),
  for (final l in [
    for (final l in plan.levels)
      if (l.workspaceId == workspaceId) l,
  ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder))) ...[
    PurchasePlace(kind: 'level', id: l.id, name: l.name),
    for (final o in plan.offices)
      if (o.levelId == l.id)
        PurchasePlace(kind: 'office', id: o.id, name: o.name),
  ],
];

/// The places a line can name in the demonstration; none until the demo
/// space hands its own over.
mixin DemoPurchasePlaces implements PurchaseRepository {
  List<PurchasePlace> Function(String workspaceId) placesOf = (_) => const [];

  @override
  Future<List<PurchasePlace>> fetchPlaces(String workspaceId) async =>
      placesOf(workspaceId);
}
