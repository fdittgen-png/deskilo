// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- the words for what the server names as missing from a
// standalone draft (stable keys, 0820): a line's own facts, the draft's, and
// every essential the existing invoice refusals already name. #4418: the keys
// are decoded once in the domain; this switches on the names.
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_missing.dart' show lineChargedVat;
import '../../domain/sales_policy.dart';
import '../../domain/standalone_missing.dart';
import '../orders/partial_delivery_field.dart';
import '../widgets/invoice_missing_sales_tax.dart';

String _text(AppLocalizations l, String key) {
  final line = standaloneLineMissing(key);
  // a line recorded with VAT has one sentence, here and for the invoice of a month
  if (line == null || lineChargedVat(key) != null) return _draftText(l, key);
  final fact = _lineFact(l, line.fact) ?? _goodsFact(l, line.fact) ?? _abroadFact(l, line.fact) ?? _placeFact(l, line.fact) ?? line.raw;
  return l.standaloneInvoiceMissingLine(line.position, switch (line.component) {
    final component? => l.standaloneFieldOfComponent(component, fact),
    null => fact,
  });
}

String? _lineFact(AppLocalizations l, StandaloneLineFact fact) => switch (fact) {
  StandaloneLineFact.description => l.standaloneFieldDescription,
  StandaloneLineFact.quantity => l.standaloneFieldQuantity,
  StandaloneLineFact.unit => l.standaloneFieldUnit,
  StandaloneLineFact.unitPrice => l.standaloneFieldPrice,
  StandaloneLineFact.baseQuantity => l.standaloneFieldBase,
  StandaloneLineFact.basis => l.standaloneFieldBasis,
  StandaloneLineFact.supply => l.standaloneFieldSupply,
  StandaloneLineFact.vatRate => l.standaloneFieldVatRate,
  StandaloneLineFact.amount => l.standaloneFieldAmount,
  StandaloneLineFact.lineId => l.standaloneFieldLineId,
  StandaloneLineFact.service => l.standaloneFieldService,
  StandaloneLineFact.lineNoDigits => l.lineNumberNotDigits,
  StandaloneLineFact.lineNoRange => l.lineNumberOutOfRange,
  StandaloneLineFact.lineNoTaken => l.lineNumberTaken,
  StandaloneLineFact.origin => l.lineOriginKept,
  StandaloneLineFact.rental => l.standaloneFieldRental,
  StandaloneLineFact.rentalCancelled => l.standaloneFieldRentalCancelled,
  StandaloneLineFact.rentalTwice => l.standaloneFieldRentalTwice,
  StandaloneLineFact.priceSource => l.standaloneFieldPrice,
  StandaloneLineFact.requestedOn => l.orderFieldRequestedOn,
  StandaloneLineFact.deliveryAddress => l.handoverAddressField,
  StandaloneLineFact.shipConfirmedOn => l.orderFieldShipsOn,
  _ => null,
};

/// What to do about the building abroad a line is work on.
String? _placeFact(AppLocalizations l, StandaloneLineFact fact) => switch (fact) {
  StandaloneLineFact.placeVat => l.buildingPlaceAskOwes,
  StandaloneLineFact.placeVatBuyer => l.buildingPlaceAskBuyer,
  StandaloneLineFact.placeCountry => l.buildingPlaceUnknown,
  _ => null,
};

/// What a line sells, and on a goods line what the stock says when it would leave.
String? _goodsFact(AppLocalizations l, StandaloneLineFact fact) => switch (fact) {
  StandaloneLineFact.sells => l.standaloneFieldSells,
  StandaloneLineFact.item => l.standaloneFieldItem,
  StandaloneLineFact.variant => l.standaloneFieldVariant,
  StandaloneLineFact.lot => l.standaloneFieldLot,
  StandaloneLineFact.units => l.standaloneFieldPieces,
  StandaloneLineFact.goodsOff => l.standaloneFieldGoodsOff,
  StandaloneLineFact.goodsCrossBorder => l.standaloneFieldGoodsAbroad,
  StandaloneLineFact.goodsHomeVat => l.goodsAbroadFactHomeVat,
  StandaloneLineFact.goodsDeliveryCountry => l.goodsAbroadFactDeliveryCountry,
  StandaloneLineFact.stockNotEnough => l.standaloneFieldStockShort,
  StandaloneLineFact.goodsOut => l.standaloneFieldGoodsOut,
  StandaloneLineFact.stockPieces => l.standaloneFieldStockPieces,
  StandaloneLineFact.stockLot => l.standaloneFieldStockLot,
  StandaloneLineFact.stockLotExpired => l.standaloneFieldStockExpired,
  StandaloneLineFact.stock => l.standaloneFieldStock,
  _ => null,
};

/// What goods for a customer abroad lack before they are without VAT, or why they are refused.
String? _abroadFact(AppLocalizations l, StandaloneLineFact fact) => switch (fact) {
  StandaloneLineFact.goodsSender => l.goodsAbroadFactSender,
  StandaloneLineFact.goodsFromPostalCode => l.goodsAbroadFactFromPostalCode,
  StandaloneLineFact.goodsPostalCode => l.goodsAbroadFactPostalCode,
  StandaloneLineFact.goodsBuyerCapacity => l.goodsAbroadFactBuyerCapacity,
  StandaloneLineFact.goodsBuyerVatId => l.goodsAbroadFactBuyerVatId,
  StandaloneLineFact.goodsVatIdHome => l.goodsAbroadFactVatIdHome,
  StandaloneLineFact.goodsVatIdCountry => l.goodsAbroadFactVatIdCountry,
  StandaloneLineFact.goodsVatIdInvalid => l.goodsAbroadFactVatIdInvalid,
  StandaloneLineFact.goodsVatCheck => l.goodsAbroadFactVatCheck,
  StandaloneLineFact.goodsVatCheckNoAnswer => l.goodsAbroadFactVatCheckNoAnswer,
  StandaloneLineFact.goodsDeposit => l.goodsAbroadFactDeposit,
  StandaloneLineFact.goodsTerritory => l.goodsAbroadFactTerritory,
  StandaloneLineFact.goodsSenderCustomer => l.goodsAbroadFactSenderCustomer,
  StandaloneLineFact.goodsPrivate => l.goodsAbroadFactPrivate,
  StandaloneLineFact.goodsThirdCountry => l.goodsAbroadFactThirdCountry,
  StandaloneLineFact.goodsCharge => l.goodsAbroadFactCharge,
  _ => null,
};

String _draftText(AppLocalizations l, String key) => switch (StandaloneDraftFact.fromWire(key)) {
    StandaloneDraftFact.serviceDate => l.standaloneFactServiceDate,
    StandaloneDraftFact.dueOn => l.standaloneFactDueDate,
    StandaloneDraftFact.dueOnBeforeIssue => l.standaloneFactDueDatePast,
    StandaloneDraftFact.dueOnTooFar => l.standaloneFactDueDateFar,
    StandaloneDraftFact.lines => l.standaloneFactLines,
    StandaloneDraftFact.linesTooMany => l.standaloneFactTooManyLines,
    StandaloneDraftFact.totalAmount => l.standaloneFactAmount,
    StandaloneDraftFact.totalNotPositive => l.standaloneFactTotal,
    StandaloneDraftFact.totalMismatch => l.standaloneFactTotalMismatch,
    StandaloneDraftFact.currency => l.standaloneFactCurrency,
    StandaloneDraftFact.unknownSubject => l.standaloneFactUnknownSubject,
    StandaloneDraftFact.goodsCustomerCountry => l.goodsAbroadFactCustomerCountry,
    StandaloneDraftFact.stockSalePlace => l.standaloneFactSalePlace,
    StandaloneDraftFact.goodsOff => l.standaloneFieldGoodsOff,
    StandaloneDraftFact.draftStale || StandaloneDraftFact.draftUnknown => l.standaloneFactStale,
    StandaloneDraftFact.draftClosed => l.standaloneFactClosed,
    StandaloneDraftFact.approvalRequired => l.standaloneFactApproval,
    StandaloneDraftFact.salesTaxUnsupported => l.standaloneFactSalesTax,
    StandaloneDraftFact.depositUnpaid => l.standaloneFactDepositUnpaid,
    StandaloneDraftFact.depositExceeds => l.standaloneFactDepositExceeds,
    StandaloneDraftFact.unknown => invoiceMissingLabel(l, key),
  };

/// The missing facts of a preview or a refusal, worded and joined: what a sentence of any surface names.
String standaloneMissingList(AppLocalizations l, List<String> keys) => [for (final k in keys) _text(l, k)].join('; ');

/// The missing facts of a preview or a refusal, as one sentence.
String standaloneMissingSentence(AppLocalizations l, List<String> keys) =>
    l.standaloneInvoiceMissing(standaloneMissingList(l, keys));

/// Why the delivery charge [charge] names may not stand: the feature is off, or the level that stops the charges.
String _chargeText(AppLocalizations l, StoppedCharge charge) => charge.source == stoppedChargeFeature
    ? l.documentChargesOff(charge.position)
    : l.documentChargeStopped(
        charge.position,
        partialDeliverySourceText(
          l,
          PartialDelivery(allowed: false, source: SalesPolicySource.of(charge.source), sourceWord: charge.source),
        ),
      );

/// #5002 -- what a quote or an order lacks, worded: a whole line, the document's own dates, and every fact an invoice
/// draft names the same way. Never an identifier.
String salesDocumentMissingList(AppLocalizations l, List<String> keys) => [
  for (final k in keys)
    switch ((SalesDocumentFact.fromWire(k), wholeLineMissing(k))) {
      (SalesDocumentFact.validUntil, _) => l.quoteFieldValidUntil,
      (SalesDocumentFact.requestedOn, _) => l.orderFieldRequestedOn,
      (SalesDocumentFact.shipConfirmedOn, _) => l.orderFieldShipsOn,
      (SalesDocumentFact.decidedOn, _) => l.quoteFieldDecidedOn,
      (SalesDocumentFact.deliveryMode, _) => l.handoverField,
      (SalesDocumentFact.addresses || SalesDocumentFact.deliveryAddress, _) => l.handoverAddressField,
      (SalesDocumentFact.deliveryTerm || SalesDocumentFact.deliveryTermCode, _) => l.handoverTermField,
      (SalesDocumentFact.deliveryTermPlace, _) => l.handoverTermPlaceField,
      (SalesDocumentFact.goodsWay || SalesDocumentFact.goodsWaySender, _) => l.goodsAbroadSenderField,
      (SalesDocumentFact.goodsWayTo, _) => l.goodsAbroadWayTo,
      (SalesDocumentFact.buyerVatId, _) => l.documentVatIdField,
      (_, final line?) => l.documentLineIncomplete(line),
      _ => switch (stoppedCharge(k)) {
        final charge? => _chargeText(l, charge),
        null => _text(l, k),
      },
    },
].join('; ');
