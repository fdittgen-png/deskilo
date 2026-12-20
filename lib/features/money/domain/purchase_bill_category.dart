// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The expense category of a supplier bill after its capture: which bills may still change it, the change that files a
// draft under another one (`set_purchase_category_v1`, the category alone), and the purchase list narrowed to one
// category.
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

/// A draft bill to be filed under another expense category, and nothing else changed. Built by the purchase detail;
/// sent by `PurchaseCommands.changeBillCategory` through `PurchaseRepository.setBillCategory`, which changes the
/// category alone: the detail does not read back every field a draft holds (service dates, payer, a line's supply), so
/// sending the draft again whole would reset what another door saved.
class PurchaseBillCategoryChange {
  const PurchaseBillCategoryChange({required this.detail, required this.categoryId});

  /// The draft bill as the server last read it; its revision guards the change against a concurrent edit.
  final PurchaseDetail detail;

  /// The category the bill is filed under from now on; null files it under none.
  final String? categoryId;

  /// The bill whose category changes.
  String get purchaseId => detail.summary.id;

  /// The revision the change was read at; the server refuses it once the bill was saved since (DK409).
  int get expectedRevision => detail.revision;
}

/// What the server holds after a category change: the bill's next revision and the category it is filed under now
/// (null: none). Returned by `PurchaseRepository.setBillCategory`, so the caller knows the change committed.
typedef PurchaseCategorySet = ({int revision, String? categoryId});
