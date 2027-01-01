// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, exactQuantityScale;

import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../quotes/quote_text.dart' show composerUnitQuantity;
import '../standalone/line_unit_text.dart';

String purchaseKindLabel(AppLocalizations l10n, PurchaseKind kind) =>
    switch (kind) {
      PurchaseKind.bill => l10n.purchasesKindBill,
      PurchaseKind.creditNote => l10n.purchasesKindCreditNote,
      PurchaseKind.memberReceipt => l10n.purchasesKindReceipt,
    };

/// What [doc] is: its kind, or the withdrawal of a bill, which has the kind of a credit note and is none.
String purchaseDocumentLabel(AppLocalizations l10n, PurchaseSummary doc) =>
    doc.withdraws ? l10n.purchasesKindWithdrawal : purchaseKindLabel(l10n, doc.kind);

/// What a document is and its number ("Supplier bill INV-2026-0002"); only what it is while it has no number. A withdrawal
/// has none of its own: the number it carries is the invoice's.
String purchaseNumberTitle(AppLocalizations l10n, PurchaseSummary doc) =>
    doc.withdraws ? l10n.purchasesKindWithdrawal : purchaseNumberText(l10n, doc.kind, doc.reference);

/// Where [doc] stands in a list that does not read what it made the space owe.
String purchaseListState(AppLocalizations l10n, PurchaseSummary doc) => switch (doc.withdrawal) {
  null => purchaseStateLabel(l10n, doc.state, wire: doc.stateWire),
  final w when w.invoiceReference.isEmpty => l10n.billStateWithdrawn,
  final w => l10n.billStateWithdrawnFor(w.invoiceReference),
};

/// What a document of [kind] is and its number [reference], for a page that holds no more of it.
String purchaseNumberText(AppLocalizations l10n, PurchaseKind kind, String reference) => reference.isEmpty
    ? purchaseKindLabel(l10n, kind)
    : l10n.purchaseTitleNumber(purchaseKindLabel(l10n, kind), reference);

/// The title of the page of [detail]: what it is, its number and its supplier.
String purchaseTitle(AppLocalizations l10n, PurchaseDetail detail) =>
    [purchaseNumberTitle(l10n, detail.summary), ?detail.supplierName].join(' · ');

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

/// The words of a purchase order's [state], for a place that does not hold the order. A closed rest is said with how much
/// came of the order (`purchaseRestClosedText`); without it, and for a state this app does not know, the server's [wire]
/// text is shown.
String purchaseOrderStateLabel(AppLocalizations l10n, PurchaseOrderState state, {required String wire}) =>
    switch (state) {
      PurchaseOrderState.unknown || PurchaseOrderState.closed => l10n.unknownWireValue(wire),
      PurchaseOrderState.draft => l10n.purchasesStateDraft,
      PurchaseOrderState.sent => l10n.purchaseOrderStateSent,
      PurchaseOrderState.partlyReceived => l10n.purchaseOrderStatePartlyReceived,
      PurchaseOrderState.received => l10n.purchaseOrderStateReceived,
      PurchaseOrderState.cancelled => l10n.purchaseOrderStateCancelled,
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
String purchaseQuantityInUnit(AppLocalizations l10n, AppFormat format, ExactQuantity quantity, String unit) =>
    quantityWithUnit(l10n, quantity, unit, shown: format.quantity(quantity));

/// [quantity], already written as [shown] in the reader's or the document's format, with the word of its [unit] in its
/// number; [shown] alone where the unit is not said.
String quantityWithUnit(AppLocalizations l10n, ExactQuantity quantity, String unit, {required String shown}) {
  if (unit.isEmpty) return shown;
  return composerUnitQuantity(l10n, unit, quantity.micro / _oneInMicro, shown: shown) ??
      l10n.purchaseOrderQuantityInUnit(shown, lineUnitName(l10n, code: unit));
}

/// [quantity], kept as text, with the word of its [unit] in its number: "36 pieces", "2.5 kg". A text that is no quantity
/// is shown as it is, never dropped.
String quantityTextInUnit(AppLocalizations l10n, AppFormat format, String quantity, String unit) =>
    switch (ExactQuantity.tryParse(quantity).value) {
      final exact? => purchaseQuantityInUnit(l10n, format, exact, unit),
      null => [quantity, if (unit.isNotEmpty) lineUnitName(l10n, code: unit)].where((part) => part.isNotEmpty).join(' '),
    };

/// One whole unit in the millionths a quantity is kept in.
final BigInt _oneInMicro = BigInt.from(10).pow(exactQuantityScale);

/// What arrived of [line] against what was ordered, each with its unit ("Coffee beans: 20 kg of 40 kg received").
String purchaseOrderReceivedText(AppLocalizations l10n, AppFormat format, PurchaseOrderLine line) =>
    l10n.purchaseOrderLineReceived(
      line.text,
      purchaseQuantityInUnit(l10n, format, line.receivedQuantity, line.unit),
      purchaseQuantityInUnit(l10n, format, line.ordered, line.unit),
    );
