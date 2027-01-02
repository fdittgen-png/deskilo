// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the words of the quote screens that more than one of them
// says: a status, a server refusal, the amount of a sent revision and a date.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show parseCommercialDecimal;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactQuantity, exactQuantityScale;
import 'package:flutter/material.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart' show InvoiceStatusKind;
import '../../domain/billing_customer.dart';
import '../../domain/customer_quote.dart';
import '../../domain/order_next_step.dart';
import '../../domain/standalone_invoice.dart'
    show StandaloneLine, lineUnitComposerHour, lineUnitDay, lineUnitFlatRate, lineUnitHalfDay, lineUnitHour, lineUnitJob, lineUnitMonth, lineUnitPiece, lineUnitSession, lineUnitWeek, lineUnitYear;
import '../invoicing/invoicing_words.dart' show statusToneOf;
import '../standalone/line_pricing.dart' show linePricesRefusalText;
import '../standalone/standalone_missing_text.dart' show salesDocumentMissingList;

/// The status a person reads: a sent quote past its validity says expired.
String _statusLabel(AppLocalizations l10n, CustomerQuote q) {
  if (q.expired && q.status == QuoteStatus.sent) return l10n.quoteStatusExpired;
  return switch (q.status) {
    QuoteStatus.draft => l10n.invoicingStatusDraft,
    QuoteStatus.sent => l10n.quoteStatusSent,
    QuoteStatus.accepted => l10n.quoteStatusAccepted,
    QuoteStatus.declined => l10n.quoteStatusDeclined,
    // the customer had accepted it: that is not a sent quote the business took back
    QuoteStatus.cancelled => q.setAside == null ? l10n.quoteStatusCancelled : l10n.quoteStatusSetAside,
    QuoteStatus.converted => l10n.quoteStatusConverted,
  };
}

/// The tone of a quote's state: the invoice's tone for the same meaning
/// (`statusToneOf`), so one meaning has one colour on every money page — a
/// draft and a cancelled offer say nothing to act on, a sent one waits for
/// its customer, an accepted or invoiced one is done, a declined one is a
/// refusal, and a validity that ran out asks for a look.
StatusTone _statusTone(CustomerQuote q) => statusToneOf(
  q.expired && q.status == QuoteStatus.sent
      ? InvoiceStatusKind.onHold
      : switch (q.status) {
          QuoteStatus.draft => InvoiceStatusKind.draft,
          QuoteStatus.sent => InvoiceStatusKind.awaitingCustomer,
          QuoteStatus.accepted ||
          QuoteStatus.converted => InvoiceStatusKind.paid,
          QuoteStatus.declined => InvoiceStatusKind.eInvoiceRejected,
          QuoteStatus.cancelled => InvoiceStatusKind.cancelled,
        },
);

/// The words of the button that does [step] on [quote]: an amended quote names the revision that goes out.
String quoteStepLabel(AppLocalizations l10n, CustomerQuote quote, SalesStep step) => switch ((step, quote.amendment)) {
  (SalesStep.edit, null) => l10n.quoteEditDraft,
  (SalesStep.edit, _) => l10n.salesGoOnEditing,
  (SalesStep.send, final next?) => l10n.quoteSendRevision('${next.revision}'),
  (SalesStep.recordAnswer, _) => l10n.quoteRecordAnswer,
  (SalesStep.allAtOnce, _) => l10n.salesAtOnce,
  (SalesStep.createOrder, _) => l10n.quoteMakeOrder,
  (SalesStep.openOrder, _) => l10n.quoteOpenOrder,
  (SalesStep.openInvoice, _) => l10n.quoteConvertOpenInvoice,
  // a deposit that stands is taken off the final invoice: what is left is invoiced
  (SalesStep.invoice, _) => quote.deposit == null ? l10n.quoteConvert : l10n.quoteDepositInvoiceRest,
  _ => l10n.quoteSend,
};

/// The state of [q] in the list: a quote being amended says so, its own page says the state and the draft apart.
StatusChip quoteRowChip(AppLocalizations l10n, CustomerQuote q) => switch (q.amendment) {
  final next? => StatusChip(label: l10n.salesRevisionInDraft('${next.revision}'), tone: statusToneOf(InvoiceStatusKind.draft)),
  null => quoteStatusChip(l10n, q),
};

/// The state of [q] as the list and the quote's own page say it: its words on its tone.
StatusChip quoteStatusChip(AppLocalizations l10n, CustomerQuote q, {Key? key}) =>
    StatusChip(key: key, label: _statusLabel(l10n, q), tone: _statusTone(q));

/// What to say for a refusal of the server; nothing was written.
/// [format] writes the prices a refused sending names; every other refusal needs none.
String quoteRefusalText(AppLocalizations l10n, QuoteRefusal refusal, {AppFormat format = AppFormat.fallback}) =>
    switch (refusal.kind) {
      QuoteRefusalKind.stale => l10n.quoteStale,
      QuoteRefusalKind.state => l10n.quoteStateRefused,
      QuoteRefusalKind.expired => l10n.quoteExpiredRefusal,
      QuoteRefusalKind.needsReview => l10n.quoteConvertNeedsReview,
      QuoteRefusalKind.incomplete => l10n.quoteIncomplete(
        refusal.missing.isEmpty ? '-' : salesDocumentMissingList(l10n, refusal.missing),
      ),
      QuoteRefusalKind.pricesChanged => linePricesRefusalText(l10n, refusal.missing, format),
      QuoteRefusalKind.featureOff => l10n.quoteFeatureOff,
      QuoteRefusalKind.notAllowed => l10n.quoteNotAllowedAction,
      QuoteRefusalKind.kept => _keptText(l10n, refusal.kept),
      QuoteRefusalKind.other => causeUnknown(l10n, l10n.quoteNotChanged),
    };

/// What keeps an accepted quote from being set aside, and what to do about it first.
String _keptText(AppLocalizations l10n, QuoteKeptBy? kept) => switch (kept) {
      QuoteKeptBy.order => l10n.quoteKeptByOrder,
      QuoteKeptBy.invoice => l10n.quoteKeptByInvoice,
      QuoteKeptBy.deposit => l10n.quoteKeptByDeposit,
      QuoteKeptBy.delivery => l10n.quoteKeptByDelivery,
      QuoteKeptBy.service => l10n.quoteKeptByService,
      QuoteKeptBy.partnerOrder => l10n.quoteKeptByPartnerOrder,
      QuoteKeptBy.draft => l10n.quoteKeptByDraft,
      null => l10n.quoteStateRefused,
    };

/// The facts an incomplete quote lacks, as the server's stable keys; empty for any other refusal.
List<String> quoteMissingFacts(QuoteRefusal refusal) =>
    refusal.kind == QuoteRefusalKind.incomplete ? refusal.missing : const [];

/// A date of the offer, in the reader's own locale.
String quoteDate(BuildContext context, DateTime d) =>
    appFormatOf(context).dates(DateShape.date).format(d);

/// An amount of a sent revision, in its own currency.
String quoteAmount(BuildContext context, QuoteTotals totals) =>
    personalFormatOf(context).moneyNamed(totals.currency).formatMinor(totals.totalCents);

/// The [totals] of the [revision] in force, named while the next one is a draft; "incl. VAT" only when there is VAT in them.
String revisionTotalText(BuildContext context, int revision, QuoteTotals totals) {
  final amount = quoteAmount(context, totals);
  return totals.hasVat
      ? context.l10n.salesRevisionTotal('$revision', amount)
      : context.l10n.salesRevisionTotalPlain('$revision', amount);
}

/// What the row of [quote] says in place of a sum: the total the customer has, once one was sent; for a first draft what
/// its lines come to before VAT, or that the total waits while a part is missing.
String quoteRowAmount(BuildContext context, CustomerQuote quote) {
  if (quote.saidTotals case final totals?) return quoteAmount(context, totals);
  if (quote.shown?.missing.isNotEmpty ?? false) return context.l10n.draftTotalOpen;
  return draftNetText(context, quote.draft?.lines ?? const []);
}

/// What the [lines] of a draft come to before VAT; empty while one of them has no amount.
String draftNetText(BuildContext context, List<StandaloneLine> lines) {
  final format = appFormatOf(context);
  final nets = [for (final line in lines) quoteLineNetMinor(line, format.currencyCode)];
  if (nets.isEmpty || nets.contains(null)) return '';
  final net = nets.fold<int>(0, (sum, n) => sum + n!);
  return context.l10n.quoteNetSoFar(format.money(net, currency: format.currencyCode));
}

/// The customers' names by subject, for the rows that name one.
Map<String, String> quoteCustomerNames(List<BillingParty> customers) => {
  for (final c in customers) c.subjectId: c.displayName,
};

/// #5281 -- [count] of the composer's unit [code] in the words of [l10n] and in their number ("2,5 heures"); null for a
/// unit the business named itself, which keeps its own label. [count] picks the word only: the number reads as [shown],
/// written by the format of the page; a document gives none and reads in the format of its language.
String? composerUnitQuantity(AppLocalizations l10n, String code, num count, {String? shown}) {
  final number = shown ?? AppFormat.numberIn(l10n.localeName, count);
  return switch (code) {
    lineUnitComposerHour || lineUnitHour => l10n.standaloneUnitHoursCount(count, number),
    lineUnitDay => l10n.standaloneUnitDaysCount(count, number),
    lineUnitPiece => l10n.standaloneUnitPiecesCount(count, number),
    lineUnitJob => l10n.standaloneUnitJobsCount(count, number),
    lineUnitWeek => l10n.standaloneUnitWeeksCount(count, number),
    lineUnitMonth => l10n.standaloneUnitMonthsCount(count, number),
    lineUnitYear => l10n.standaloneUnitYearsCount(count, number),
    lineUnitFlatRate => l10n.standaloneUnitFlatRatesCount(count, number),
    lineUnitSession => l10n.standaloneUnitSessionsCount(count, number),
    lineUnitHalfDay => l10n.standaloneUnitHalfDaysCount(count, number),
    _ => null,
  };
}

/// [quantity] in the numbers of [format] and with its unit in its number ("4,5 heures"); a unit the business named itself
/// keeps its [label] after the quantity ("12 500 mot"), as the business wrote one form of it.
String _ownUnitQuantity(AppLocalizations l10n, AppFormat format, ExactQuantity quantity, {required String code, required String label}) {
  final shown = format.quantity(quantity);
  return composerUnitQuantity(l10n, code, quantity.micro / _oneInMicro, shown: shown) ??
      (label.isEmpty ? shown : l10n.purchaseOrderQuantityInUnit(shown, label));
}

/// [quantity], kept as text, in the numbers of [format] and with its unit in its number, or with the [label] the business
/// gave the unit; a text that is no quantity is shown as it is.
String ownUnitQuantityText(AppLocalizations l10n, AppFormat format, String quantity, {required String code, required String label}) =>
    switch (ExactQuantity.tryParse(quantity).value) {
      final exact? => _ownUnitQuantity(l10n, format, exact, code: code, label: label),
      null => quantity,
    };

/// One whole unit in the millionths a quantity is kept in.
final BigInt _oneInMicro = BigInt.from(10).pow(exactQuantityScale);

/// #4817 -- a line as a person reads it: "2 hours × 100.00 €", the quantity with its unit in its plural and the unit
/// price as money of [currency]; a unit of the business's own keeps its label after the quantity.
String quoteLineText(AppLocalizations l10n, AppFormat format, StandaloneLine line, String currency) {
  final quantity = ownUnitQuantityText(l10n, format, line.quantity, code: line.unitCode, label: line.unitLabel);
  final price = line.unitPriceMinorIn(currency);
  return l10n.quoteLineReading(quantity, price == null ? line.unitPrice : format.money(price, currency: currency));
}


/// What [line] comes to as entered, in minor units of [currency]: its quantity times its unit price, shared out over the
/// quantity that price is for, worked out exactly and rounded once, halves away from zero, as the issuer rounds a line. A
/// price given with VAT included counts as entered. Null while a part is missing or is no number.
int? quoteLineNetMinor(StandaloneLine line, String currency) {
  final quantity = parseCommercialDecimal(line.quantity, positive: false).value?.value;
  final price = parseCommercialDecimal(line.unitPrice, positive: false).value?.value;
  final base = parseCommercialDecimal(line.baseQuantity).value?.value;
  if (quantity == null || price == null || base == null) return null;
  final minor = quantity.units * price.units * BigInt.from(10).pow(Currencies.minorDigits(currency)) * base.denominator;
  final shared = quantity.denominator * price.denominator * base.units;
  final whole = (minor.abs() * BigInt.two + shared) ~/ (shared * BigInt.two);
  return (minor.isNegative ? -whole : whole).toInt();
}

/// #4996 -- a quotation's or an order's line as its pages show it: its number as stored, then its description.
String numberedLineText(StandaloneLine line) => switch (line.lineNo) {
  final no? when no.isNotEmpty => '$no  ${line.description}',
  _ => line.description,
};
