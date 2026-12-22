// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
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

/// A quantity as [shown] with the unit of its line ("6 kg"); a line stored without a unit shows the number alone.
String purchaseQuantityInUnit(AppLocalizations l10n, String shown, String unit) =>
    unit.isEmpty ? shown : l10n.purchaseOrderQuantityInUnit(shown, lineUnitName(l10n, code: unit));

/// What arrived of [line] against what was ordered, each with its unit ("Coffee beans: 20 kg of 40 kg received").
String purchaseOrderReceivedText(AppLocalizations l10n, AppFormat format, PurchaseOrderLine line) =>
    l10n.purchaseOrderLineReceived(
      line.description,
      purchaseQuantityInUnit(l10n, format.quantity(line.receivedQuantity), line.unit),
      purchaseQuantityInUnit(l10n, format.quantity(line.ordered), line.unit),
    );
