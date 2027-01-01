// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- the bank statement codes (0603, 0650, 0657, 0660) and the
// accounting connection codes (#2370) with their words, registered with the
// core table (lib/core/trace/feature_refusals.dart) at start.

import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/bank/bank_recorded_for_from_json.dart';
import '../domain/bank/recorded_payments_refusal_from_json.dart';
import '../domain/bank/supplier_refund_refusal_from_json.dart';
import '../domain/bank/till_cards_refusal_from_json.dart';
import '../domain/bank/till_deposit_refusal_from_json.dart';
import '../domain/book_period_refusal_from_json.dart';
import '../domain/purchase_match.dart';
import '../domain/purchase_refusal_from_json.dart';
import 'own_decision_words.dart';

/// Registers the words of the bank, of the accounting connection and of receiving suppliers' invoices; those of a supplier's refund and of the cash of a till come first, as they say more
/// of a code the bank's other decisions share.
void registerMoneyRefusals() {
  FeatureRefusals.register(_supplierRefundWords);
  FeatureRefusals.register(_creditTakeBackWords);
  FeatureRefusals.register(_tillDepositWords);
  FeatureRefusals.register(_tillCardsWords);
  FeatureRefusals.register(_recordedPaymentsWords);
  FeatureRefusals.register(_bookPeriodWords);
  FeatureRefusals.register(_moneyWords, filmed: _filmedMoneyWords);
  FeatureRefusals.register(_receivingWords);
}

/// The one refusal of a purchase that names people, as a filmed page says it; null for every other.
String? _filmedMoneyWords(AppLocalizations l10n, String code, String? details) =>
    code == DkCode.dkx11 ? _releaseWords(l10n, details, filming: true) : null;

/// Why a held payable was not released, or a decision on one's own was refused, from the server's [details].
String _releaseWords(AppLocalizations l10n, String? details, {required bool filming}) => switch (purchaseRefusalDetailFromJson(details)) {
  (release: PayableReleaseProblem.self, :final waits, lineNo: _, receiptLine: _) => ownDecisionRefusedText(l10n, waits, filming: filming),
  _ => l10n.refusalPayableRelease,
};

/// What stopped a supplier's refund on a bank movement; null for every other refusal of the same codes.
String? _supplierRefundWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkb02 || DkCode.dkb08 => switch (supplierRefundRefusalFromJson(details)) {
    SupplierRefundRefusal.nothingLeft => l10n.refusalSupplierCreditUsedUp,
    SupplierRefundRefusal.reasonMissing => l10n.bankUnmatchReasonRequired,
    // the refund has the day of the bank: no other day can be chosen for it
    SupplierRefundRefusal.closedPeriod => l10n.refusalSupplierRefundClosedPeriod,
    null => null,
  },
  _ => null,
};

/// Why an applied credit note stays; null for every other refusal of the same codes.
String? _creditTakeBackWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkg11 || DkCode.dkb08 => switch (creditTakeBackRefusalFromJson(details)) {
    CreditTakeBackRefusal.used => l10n.refusalSupplierCreditNoteUsed,
    CreditTakeBackRefusal.closedPeriod => l10n.refusalSupplierCreditNoteClosedPeriod,
    null => null,
  },
  _ => null,
};

/// What stopped the match of a bank movement with the cash of a till; null for every other refusal of the same codes.
String? _tillDepositWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkb02 || DkCode.dkb06 || DkCode.dkb08 => switch (tillDepositRefusalFromJson(details)) {
    TillDepositRefusal.nothingLeft => l10n.refusalTillDepositUsedUp,
    TillDepositRefusal.dayNotClosed => l10n.refusalTillDepositDayOpen,
    TillDepositRefusal.dayNotInBooks => l10n.refusalTillDepositDayNotInBooks,
    TillDepositRefusal.closedPeriod => l10n.refusalTillDepositClosedPeriod,
    null => null,
  },
  _ => null,
};

/// What stopped card sales of a till from being closed with a movement, or taken back; null for every other refusal of
/// the same codes.
String? _tillCardsWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkb01 || DkCode.dkb02 || DkCode.dkb06 || DkCode.dkb08 => switch (tillCardsRefusalFromJson(details)) {
    TillCardsRefusal.changed => l10n.refusalTillCardsChanged,
    TillCardsRefusal.tooMuch => l10n.refusalTillCardsTooMuch,
    TillCardsRefusal.difference => l10n.refusalTillCardsDifference,
    TillCardsRefusal.noDays => l10n.refusalTillCardsNoDays,
    TillCardsRefusal.noBankCharges => l10n.refusalTillCardsNoCharges,
    TillCardsRefusal.otherCurrency => l10n.refusalTillCardsCurrency,
    TillCardsRefusal.moneyOut => l10n.refusalTillCardsMoneyOut,
    TillCardsRefusal.notOpen => l10n.refusalTillCardsNotOpen,
    TillCardsRefusal.supplierRefund => l10n.refusalTillCardsSupplierRefund,
    TillCardsRefusal.nothingToTakeBack => l10n.refusalTillCardsNothing,
    TillCardsRefusal.closedPeriod => l10n.refusalTillCardsClosedPeriod,
    null => null,
  },
  _ => null,
};

/// What stopped a payout from being explained with payments recorded by hand, or taken back; null for every other refusal of
/// the same codes.
String? _recordedPaymentsWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkb01 || DkCode.dkb02 || DkCode.dkb06 || DkCode.dkb08 => switch (recordedPaymentsRefusalFromJson(details)) {
    RecordedPaymentsRefusal.changed => l10n.refusalRecordedPaymentsChanged,
    RecordedPaymentsRefusal.tooMuch => l10n.refusalRecordedPaymentsTooMuch,
    RecordedPaymentsRefusal.difference => l10n.refusalRecordedPaymentsDifference,
    RecordedPaymentsRefusal.noPayments => l10n.refusalRecordedPaymentsNone,
    RecordedPaymentsRefusal.billChanged => l10n.refusalRecordedPaymentsBill,
    RecordedPaymentsRefusal.nothingToTakeBack => l10n.refusalRecordedPaymentsNothing,
    RecordedPaymentsRefusal.closedPeriod => l10n.refusalTillCardsClosedPeriod,
    null => null,
  },
  _ => null,
};

/// Why a movement is not given to an invoice, or what it paid not undone: the whole movement is the payment of another
/// customer, who is named, or the match did more than link a payment.
String _boundMatchWords(AppLocalizations l10n, String? details) => switch (bankRecordedForFromJson(details)?.customer) {
  null => l10n.refusalBankMatchBeyondLink,
  '' => l10n.refusalBankRecordedForOther,
  final customer => l10n.refusalBankRecordedFor(customer),
};

/// Why a period of the books was not closed, or a return whose filing would close one not filed, and from which day it can
/// be; null for every other code.
String? _bookPeriodWords(AppLocalizations l10n, String code, String? details) => switch (code == DkCode.dkb09 ? bookPeriodRefusalFromJson(details) : null) {
  null when code != DkCode.dkb09 => null,
  (:final from?, overlap: _, :final ofReturn) => switch (AppFormat(locale: l10n.localeName, currencyCode: '').dates(DateShape.date).format(from)) {
    final day when ofReturn => l10n.refusalBookPeriodReturnNotOver(day),
    final day => l10n.refusalBookPeriodNotOver(day),
  },
  (from: null, overlap: true, ofReturn: _) => l10n.refusalBookPeriodOverlap,
  _ => l10n.bookPeriodsRefused,
};

String? _moneyWords(AppLocalizations l10n, String code, String? details) =>
    switch (code) {
      // DKA01: the issuer was connected meanwhile, by someone else.
      DkCode.dka01 => l10n.refusalChangedMeanwhile,
      DkCode.dka02 => l10n.refusalAccountingClosed,
      DkCode.dka03 => l10n.refusalAccountingValue,
      // #4531 (1029): an account or item map whose role no account of the chart carries.
      DkCode.dka04 => l10n.refusalAccountingMapAccount,
      DkCode.dkb01 => l10n.refusalBankLineDecided,
      DkCode.dkb02 => l10n.refusalBankLineRefused,
      DkCode.dkb03 => l10n.refusalBankFileRefused,
      DkCode.dkb04 => _boundMatchWords(l10n, details),
      DkCode.dkb05 => l10n.refusalBankMatchSeveralPayments,
      DkCode.dkb06 => l10n.refusalBankMatchClosedPeriod,
      DkCode.dkb07 => l10n.refusalBankMatchUndoLaterFirst,
      // #4492 (0978): a goods movement or a payment dated inside a closed period of the books.
      DkCode.dkb08 => l10n.refusalBooksClosedPeriodDated,
      // #4479 (0994): the VAT treatment of an expense is not accepted (a rate that is not the space's, a supplier abroad's VAT with a rate of the space).
      DkCode.dkv02 => l10n.refusalExpenseVat,
      // #4512 (0998): an expense category that is unknown, retired or not the business's own.
      DkCode.dkx01 => l10n.refusalExpenseCategory,
      // #4518 (1003): a supplier contact, its role or its terms are refused.
      DkCode.dkx02 => l10n.refusalSupplierContact,
      // #4522 (1013): a payment-term profile that is unknown, retired or not the business's own, or a value of it refused.
      DkCode.dkx03 => l10n.refusalPaymentTermProfile,
      // #4529 (1018): a service category that is unknown, retired or not the business's own.
      DkCode.dkx04 => l10n.refusalServiceCategory,
      // #4532 (1027): an accounting export profile that is unknown or not the business's own, or a value of it refused.
      DkCode.dkx05 => l10n.refusalAccountingExportProfile,
      // #4539: a country, a currency or a language of the master data that its reference does not hold; the detail names the field.
      DkCode.dkx08 => l10n.refusalMasterReference,
      // #4534 (1036): a privacy record or notice refused (DKX06), a retention hold refused (DKX07): the reason is in the detail.
      DkCode.dkx06 => l10n.refusalPrivacyRecord,
      DkCode.dkx07 => l10n.refusalRetentionHold,
      // #4533 (1038): a VAT return refused for its state (filed, overlapping a filed one, a period that is no period, a business not VAT
      // registered) or changed outside its commands; the detail names which.
      DkCode.dkv04 => l10n.refusalVatReturn,
      _ => _purchaseControlWords(l10n, code, details),
    };

/// #4968 (1152): a supplier invoice reference already held, a payable held for its variance, a release without its
/// reason, and a receipt line refused (its detail names the line and the problem, purchase_refusal_from_json.dart).
String? _purchaseControlWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkx09 => l10n.refusalSupplierReferenceTaken,
  DkCode.dkx10 => l10n.refusalPayableHeld,
  DkCode.dkx11 => _releaseWords(l10n, details, filming: false),
  // a day package without a price is not bought; the way to more time is the request beside it
  DkCode.dkg11 when details?.contains('"package_no_price"') ?? false => l10n.refusalPackageNoPrice(l10n.quotaRequestButton),
  DkCode.dkg11 => switch (purchaseAmountRefusalFromJson(details)) {
    PurchaseAmountRefusal.aboveCredit => l10n.refusalAboveSupplierCredit,
    PurchaseAmountRefusal.aboveRemaining => l10n.refusalAboveWhatIsOwed,
    null => null,
  },
  DkCode.dkx12 => _receiptLineWords(l10n, purchaseRefusalDetailFromJson(details)),
  // #5203 (1216): a contract the business pays itself, a value of it refused (the detail names the field).
  DkCode.dkx13 => l10n.refusalBusinessContract,
  _ => null,
};

String _receiptLineWords(AppLocalizations l10n, PurchaseRefusalDetail d) => switch (d.receiptLine) {
  ReceiptLineProblem.reason => l10n.refusalReceiptRejectionReason(d.lineNo),
  // a delivery's quantity or an order line's: the same six decimals
  ReceiptLineProblem.scale => l10n.refusalQuantityDecimals(d.lineNo),
  ReceiptLineProblem.duplicate => l10n.refusalReceiptLineTwice(d.lineNo),
  _ => l10n.refusalReceiptQuantities(d.lineNo),
};

/// Why receiving suppliers' invoices is not turned on, or one of them is not taken into the inbox, by the reason the
/// server names in [details];
/// null for every other code.
String? _receivingWords(AppLocalizations l10n, String code, String? details) => switch ((code, details)) {
  (DkCode.dki14, 'feature_off') => l10n.refusalReceivingFeatureOff(l10n.featureEinvoiceCustomerDeliveryTitle),
  (DkCode.dki14, 'provider') => l10n.refusalReceivingProvider,
  (DkCode.dki14, 'incomplete') => l10n.refusalReceivingIncomplete,
  (DkCode.dki14, _) => l10n.refusalReceivingNotReady,
  (DkCode.dki16, 'already_here') => l10n.refusalInboxAlreadyHere,
  (DkCode.dki16, 'totals_differ') => l10n.eInvoiceArrivedTotalsDiffer,
  (DkCode.dki17, _) => l10n.refusalWriteoffPaymentWaits,
  (DkCode.dki16, _) => l10n.eInvoiceInboxUnreadable,
  _ => null,
};
