// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The expense category of a supplier bill after its capture: which bills may still change it, the draft that changes
// it through the bill's own save (`save_purchase_draft_v1`), and the purchase list narrowed to one category.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase.dart';

/// Whether [detail]'s category may still be changed: a supplier bill while it is a draft. The server allows an edit
/// of a draft only; an approved bill is booked under its category.
bool mayChangeBillCategory(PurchaseDetail detail) =>
    detail.summary.kind == PurchaseKind.bill && detail.summary.state == PurchaseState.draft;

/// [purchases] filed under [categoryId], in their order; all of them when [categoryId] is null (no filter chosen).
List<PurchaseSummary> purchasesInCategory(Iterable<PurchaseSummary> purchases, String? categoryId) => [
  for (final p in purchases)
    if (categoryId == null || p.categoryId == categoryId) p,
];

/// A draft bill saved again as its detail read it, under another expense category. Used by the purchase detail: the
/// save of a draft rewrites the whole document (its lines included), so the change carries everything the detail
/// read, and only the category differs.
class PurchaseBillCategoryChange implements PurchaseDraft {
  const PurchaseBillCategoryChange({required this.detail, required this.categoryId});

  /// The draft bill as the server last read it; its revision guards the save against a concurrent edit.
  final PurchaseDetail detail;

  /// The category the bill is filed under from now on; null files it under none.
  final String? categoryId;

  @override
  String? get purchaseId => detail.summary.id;

  @override
  int get expectedRevision => detail.revision;

  @override
  PurchaseKind get kind => PurchaseKind.bill;

  @override
  String get category => '';

  @override
  String get reference => detail.summary.reference;

  @override
  DateTime? get originalDate => detail.summary.originalDate;

  @override
  DateTime? get dueOn => detail.dueOn;

  @override
  List<PurchaseLineDraft> get lines => [for (final l in detail.lines) _lineOf(l)];

  /// [line] as a draft line sends it again: its amounts, purpose, place and item unchanged.
  static PurchaseLineDraft _lineOf(PurchaseLine line) => PurchaseLineDraft(
    grossCents: line.grossCents,
    description: line.description,
    taxCents: line.taxCents,
    taxRatePercent: line.taxRatePercent,
    recoverableTaxCents: line.recoverableTaxCents,
    recognitionKind: line.recognitionKind,
    place: _placeOf(line),
    item: line.serviceId == null
        ? null
        : PurchaseItem(serviceId: line.serviceId!, quantity: line.quantity, unit: line.unit),
  );

  /// Where [line]'s cost belongs, as a draft names it: its resource when it has one (the server derives the site
  /// from it), else its site. Sending only one keeps the line as it was; the name is not sent.
  static PurchasePlace? _placeOf(PurchaseLine line) {
    if (line.resourceKind case final kind? when line.resourceId != null) {
      return PurchasePlace(kind: kind, id: line.resourceId!, name: line.placeName);
    }
    if (line.costSiteId case final site?) return PurchasePlace(kind: 'site', id: site, name: line.placeName);
    return null;
  }

  @override
  Map<String, Object?> toPayload() {
    final s = detail.summary;
    return {
      'purchase_id': s.id,
      'kind': PurchaseKind.bill.wire,
      'supplier_id': s.supplierId,
      'original_reference': s.reference,
      'original_date': _day(s.originalDate),
      // The save rewrites the day it came in too: sent back as read, or the draft would lose it.
      'received_on': _day(s.receivedOn),
      'due_on': _day(detail.dueOn),
      'lines': [for (final l in lines) l.toJson()],
      if (s.currency.isNotEmpty) 'currency': s.currency,
      'category_id': categoryId,
    };
  }
}

String? _day(DateTime? d) => d == null ? null : isoDay(d);
