// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../../domain/standalone_invoice.dart' show lineUnitPiece;
import '../quotes/quote_text.dart' show composerUnitQuantity;
import '../standalone/line_unit_text.dart';

String purchaseKindLabel(AppLocalizations l10n, PurchaseKind kind) =>
    switch (kind) {
      PurchaseKind.bill => l10n.purchasesKindBill,
      PurchaseKind.creditNote => l10n.purchasesKindCreditNote,
      PurchaseKind.memberReceipt => l10n.purchasesKindReceipt,
    };

/// The words of a document's [state]; a state this app does not know is
/// shown as the server's [wire] text (#3730).
String purchaseStateLabel(
  AppLocalizations l10n,
  PurchaseState state, {
  String wire = '',
}) =>
    switch (state) {
      PurchaseState.unknown => l10n.unknownWireValue(wire),
      PurchaseState.draft => l10n.purchasesStateDraft,
      PurchaseState.pending => l10n.purchasesStatePending,
      PurchaseState.approved => l10n.purchasesStateApproved,
      PurchaseState.rejected => l10n.purchasesStateRejected,
      PurchaseState.cancelled => l10n.purchasesStateCancelled,
    };

/// #2576 — what a purchase line is for, in plain words; `unresolved` asks
/// for a review.
String purchasePurposeLabel(AppLocalizations l10n, PurchasePurpose purpose) =>
    switch (purpose) {
      PurchasePurpose.operating => l10n.purchasesPurposeOperating,
      PurchasePurpose.stock => l10n.purchasesPurposeStock,
      PurchasePurpose.asset => l10n.purchasesPurposeAsset,
      PurchasePurpose.prepayment => l10n.purchasesPurposePrepayment,
      PurchasePurpose.deposit => l10n.purchasesPurposeDeposit,
      PurchasePurpose.unresolved => l10n.purchasesPurposeReview,
    };

/// #5002 -- the number a purchase order shows and prints: its series number once sent, "Draft" before.
String purchaseOrderNumberText(AppLocalizations l10n, PurchaseOrder order) =>
    order.shownNumber ?? l10n.purchasesStateDraft;

/// How an order is named on the screen: its number once it has one; before that the day the draft was started, its lines
/// and what it comes to, so two drafts to one supplier are told apart.
String purchaseOrderHeading(AppLocalizations l10n, AppFormat format, PurchaseOrder order) {
  if (order.state != PurchaseOrderState.draft || order.shownNumber != null) return purchaseOrderNumberText(l10n, order);
  final total = format.moneyIn(order.currency).formatMinor(order.totalCents);
  return switch (order.createdAt) {
    final started? => l10n.purchaseOrderDraftOf(format.monthDay(started), order.lines.length, total),
    null => l10n.purchaseOrderDraftUndated(order.lines.length, total),
  };
}

/// [quantity] with the word of its [unit] in its number ("2 pieces", "6 kg"); a line stored without a unit shows the
/// number alone.
String purchaseQuantityInUnit(AppLocalizations l10n, AppFormat format, ExactQuantity quantity, String unit) {
  final shown = format.quantity(quantity);
  // the number only picks the word: what is shown stays exact
  final count = double.parse(quantity.text);
  return switch (unit) {
    '' => shown,
    lineUnitPiece => l10n.purchaseOrderPieces(count, shown),
    _ => composerUnitQuantity(l10n, unit, count) ?? l10n.purchaseOrderQuantityInUnit(shown, lineUnitName(l10n, code: unit)),
  };
}

/// What arrived of [line] against what was ordered, each with its unit ("Coffee beans: 20 kg of 40 kg received").
String purchaseOrderReceivedText(AppLocalizations l10n, AppFormat format, PurchaseOrderLine line) =>
    l10n.purchaseOrderLineReceived(
      line.description,
      purchaseQuantityInUnit(l10n, format, line.receivedQuantity, line.unit),
      purchaseQuantityInUnit(l10n, format, line.ordered, line.unit),
    );
