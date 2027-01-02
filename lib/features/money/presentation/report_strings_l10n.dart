// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/country_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/i18n/rate_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/payment_method.dart';
import 'invoicing/credit_note_words.dart';
import 'payment_method_labels.dart';
import 'quotes/quote_text.dart' show composerUnitQuantity;

/// #1061 — the ONE place a document's words are read out of the ARB.
/// Every value here is exactly the `l10n?.x ?? 'default'` the builders
/// used to compute inline, so a rendered document is byte-identical
/// before and after the seam.
ReportStrings reportStringsOf(
  AppLocalizations l10n, {
  String? dateLocale,
  required String? formatLocale,
}) {
  return ReportStrings(
    localeName: l10n.localeName,
    dateLocale: dateLocale,
    formatLocale: formatLocale,
    depositReceivedLine: l10n.invoicePdfDepositReceived,
    exemptCertificate: l10n.invoicePdfExemptCertificate,
    correctionReasonLine: (reason) => l10n.creditReasonPrinted(creditNoteReasonText(l10n, reason)),
    paymentTermsDefault: l10n.invoiceLegalPaymentTermsDefault,
    latePenaltyDefault: l10n.invoiceLegalLatePenaltyDefault,
    recoveryDefault: l10n.invoiceLegalRecoveryDefault,
    escompteDefault: l10n.invoiceLegalEscompteDefault,
    accessorySupplements: l10n.billAccessorySupplements,
    levelReservations: l10n.levelSupplementLabel,
    officeReservations: l10n.officeSupplementLabel,
    deskReservations: l10n.deskSupplementLabel,
    lineAdjustment: l10n.invoiceLineAdjustment,
    categoryPayment: l10n.eventTypePayment,
    categoryExpense: l10n.ledgerCategoryExpense,
    categorySubscription: l10n.ledgerCategorySubscription,
    categoryOverage: l10n.ledgerCategoryOverage,
    categoryAdjustment: l10n.ledgerCategoryAdjustment,
    categoryService: l10n.eventTypeServiceCharge,
    courtesyMr: l10n.courtesyMr,
    courtesyMrs: l10n.courtesyMrs,
    paymentsCredits: l10n.billPaymentsCredits,
    agreementExtraHalfDay: l10n.agreementExtraHalfDay,
    ownPricesOverview: l10n.ownPricesOverview,
    ownPricesAgreement: l10n.ownPricesAgreement,
    priceNotSet: l10n.ownPricesNotSet,
    priceFree: l10n.ownPricesFree,
    priceWhenExtra: l10n.ownPricesWhenExtra,
    priceWhenService: l10n.ownPricesWhenService,
    priceWhenPlace: l10n.ownPricesWhenPlace,
    priceWhenAccessory: l10n.ownPricesWhenAccessory,
    priceWhenPackage: l10n.ownPricesWhenPackage,
    pricesWithVat: l10n.ownPricesWithVat,
    pricesWithSalesTax: l10n.ownPricesWithSalesTax,
    pricesWithoutVat: l10n.ownPricesWithoutVat,
    ownPricesSince: l10n.ownPricesSince,
    ownPricesAsOf: l10n.ownPricesAsOf,
    ownPricesNext: l10n.ownPricesNext,
    ownPricesDiscount: l10n.ownPricesDiscount,
    ownPricesHalfDays: l10n.ownPricesHalfDays,
    ownPricesPlaces: l10n.ownPricesPlaces,
    eventTypePayment: l10n.eventTypePayment,
    paymentsPendingTag: l10n.paymentsPendingTag,
    awaitingVerification: l10n.invoiceStatusUnverified,
    overage: l10n.billOverage,
    participation: l10n.billParticipation,
    subscription: l10n.billSubscription,
    participationMonth: l10n.billParticipationMonth,
    subscriptionMonth: l10n.billSubscriptionMonth,
    nameDashLabel: l10n.titleDashDetail('{name}', '{label}'),
    cancelledLine: l10n.invoiceLineCancelled,
    creditedLine: l10n.invoiceCreditNoteCitesLine,
    noVatGoodsExported: l10n.invoiceNoVatGoodsExported,
    noVatServicesOutside: l10n.invoiceNoVatServicesOutside,
    noVatGoodsAndServicesOutside: l10n.invoiceNoVatGoodsAndServicesOutside,
    noVatReverseCharge: l10n.invoiceNoVatReverseCharge,
    daysOpen: l10n.reminderPdfDaysOpenLine,
    daysLate: l10n.moneyOverdueBy,
    unitQuantity: (code, count) => composerUnitQuantity(l10n, code, count),
    ownUnitQuantity: (quantity, unit) =>
        l10n.purchaseOrderQuantityInUnit(AppFormat(locale: l10n.localeName, currencyCode: '').quantityText(quantity), unit),
    onDate: l10n.invoicePdfOnDate,
    countryName: (code) => localizedCountryName(l10n, code),
    paymentMethodLine: (method) => switch (PaymentMethod.fromWire(method)) {
      final known? => l10n.orderPaymentMethodLine(paymentMethodLabel(l10n, known)),
      null => '',
    },
    termsDue: (days, endOfMonth) => endOfMonth
        ? l10n.paymentTermsClauseDueEndOfMonth(days)
        : l10n.paymentTermsClauseDue(days),
    termsDiscount: (pct, days) => l10n.paymentTermsClauseDiscount(pct, days),
    termsLatePenalty: l10n.paymentTermsClauseLatePenalty,
    termsRecovery: l10n.paymentTermsClauseRecovery,
    taxRuleIssuing: l10n.invoiceTaxRuleIssuing,
    taxRuleRate: l10n.invoiceTaxRuleRate,
    // Four whole sentences rather than joined pieces: the order of the days
    // belongs to each language.
    taxRuleRead: (rule, from, on, {required ofCorrected}) => switch ((from.isEmpty, ofCorrected)) {
      (false, false) => l10n.invoiceTaxRuleVersion(rule, from, on),
      (true, false) => l10n.invoiceTaxRuleFirstVersion(rule, on),
      (false, true) => l10n.invoiceTaxRuleVersionCorrected(rule, from, on),
      (true, true) => l10n.invoiceTaxRuleFirstVersionCorrected(rule, on),
    },
    percentText: (pct) => ratePercentText(pct, locale: formatLocale),
    moneyText: (minor, currency) =>
        documentMoneyFormat(currency, locale: formatLocale).formatMinor(minor),
  );
}

/// The widget boundary: what a screen hands a builder. A document
/// rendered in the READER's language (not the viewer's) passes the
/// resolved bundle and its locale — the `l10nOverride` / `localeName`
/// pair the builders used to take themselves.
ReportStrings reportStringsFor(
  BuildContext context, {
  AppLocalizations? l10n,
  String? localeName,
}) =>
    reportStringsOf(
      l10n ?? context.l10n,
      dateLocale: localeName ?? Localizations.maybeLocaleOf(context)?.toString(),
      formatLocale: appFormatOf(context).locale,
    );
