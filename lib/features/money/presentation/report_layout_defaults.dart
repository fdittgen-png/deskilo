// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #874 — the app's side of the default letter layouts: the words in
// the reader's language, and the resolution with the owner's design
// (positioned OR banded) in front. The layouts themselves are pure
// Dart in the domain so the CLI prints them too.
import '../../../core/vat/tax_reference_active.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_kind.dart';
import '../domain/report_letter_layouts.dart';
import '../domain/report_order_heading.dart';
import 'report_defaults.dart';
import 'report_defaults_letters.dart' show agreementTitle;
import 'report_kind_labels.dart';

export '../domain/report_letter_layouts.dart'
    show LetterStrings, defaultLetterLayoutXml, isPersonFacingKind, resolveLayoutXml;

LetterStrings _letterStringsOf(AppLocalizations l10n, {bool salesTax = false}) => LetterStrings(
      creditNote: l10n.invoicePdfCreditNote,
      depositInvoice: l10n.invoicePdfDeposit,
      finalInvoice: l10n.invoicePdfFinal,
      // the sentence of the pages without its term: the layout puts the term after it
      deliveryTerm: l10n.handoverTermLine('').trimRight(),
      replaces: l10n.invoicePdfReplaces,
      // #2362 -- a sales-tax invoice speaks of a subtotal and a sales tax.
      net: salesTax ? l10n.invoicePdfSubtotal : l10n.vatPdfNet,
      vat: salesTax ? l10n.invoicePdfSalesTax : l10n.vatPdfVat,
      vatNumber: l10n.legalIdentityVatId,
      usage: l10n.reportDocUsage,
      status: l10n.reportDocStatus,
      records: l10n.usageReportRecordsHeading,
      invoice: l10n.invoicePdfTitle,
      proforma: l10n.invoicePdfProforma,
      statement: l10n.invoiceTemplateDocStatement,
      everyMonth: l10n.ownPricesEveryMonth,
      onlyWhenUsed: l10n.ownPricesOnUse,
      included: l10n.ownPricesIncluded,
      payments: l10n.reportDocPayments,
      reminder: l10n.invoiceTemplateDocReminder(0).replaceAll(' 0', '').trim(),
      issuedOn: l10n.invoicePdfIssuedOn,
      dueOn: l10n.invoicePdfDueOn,
      orderRef: l10n.invoicePdfPurchaseOrder,
      serviceRef: l10n.invoicePdfBuyerReference,
      description: l10n.invoicePdfDescription,
      qty: l10n.reportColQty,
      unitPrice: l10n.reportColUnitPrice,
      total: l10n.reportColTotal,
      paymentsLabel: l10n.invoicePdfPayments,
      balance: l10n.invoiceBalance,
      regards: l10n.reportRegards,
      page: l10n.invoicePdfPage,
      purchaseOrder: l10n.reportDocPurchaseOrder,
      expectedOn: l10n.reportExpectedDelivery,
      quote: l10n.reportDocQuote,
      validUntil: l10n.quoteFieldValidUntil,
      order: l10n.reportDocOrder,
      orderedOn: l10n.orderFieldOrderedOn,
      wantedBy: l10n.orderFieldRequestedOn,
      shipsOn: l10n.orderFieldShipsOn,
      listPrice: l10n.linePriceList,
      orderDiscount: l10n.orderDiscountField,
      fromQuote: l10n.reportDocQuote,
      // the sentence without its code: the layout puts the code after it
      yourArticle: l10n.orderLineYourArticle('').trimRight(),
      deliveryNote: l10n.reportDocDeliveryNote,
      deliveredOn: l10n.deliveryNoteDeliveredOnLabel,
      deliveredFor: l10n.deliveryNoteForLabel,
      left: l10n.deliveryNoteLeftLabel,
      // #4892 — the words the bill and the invoice sheet already say it with.
      statusNet: l10n.statusNet,
      invoiceTotal: l10n.billInvoiceTotal,
      paidSoFar: l10n.billInvoicePaid,
      credited: l10n.billInvoiceCredited,
      remaining: l10n.billInvoiceRemaining,
      paymentReference: l10n.invoicePdfPaymentReference,
      memberNumber: l10n.memberNumberLabel,
      unitNet: l10n.reportColUnitNet,
      lineNet: l10n.reportColLineNet,
      totalGross: l10n.invoicePdfTotalGross,
      supplied: l10n.invoicePdfSupplied('{{ period }}'),
      correctsOf: l10n.invoicePdfCorrectsOf('{{ corrected_number }}', '{{ corrected_issued }}'),
      corrects: l10n.invoicePdfCorrects('{{ corrected_number }}'),
      newDeadline: l10n.reminderPdfNewDeadline('{{ new_deadline }}'),
    );

/// The line under the title of a letter whose body is the bands': the member, the period and the day it is dated, each
/// only where the document has it. A [reminder] is dated by itself: `issued` is the day of its invoice.
String _underTitle({required bool reminder}) {
  final day = reminder ? 'reminder_date' : 'issued';
  return '{{ member }}'
      '{% if period != "" %}{% if member != "" %} · {% endif %}{{ period }}{% endif %}'
      '{% if $day != "" %}{% if member != "" or period != "" %} · {% endif %}{{ $day }}{% endif %}';
}

/// The footer of the bands without the lines the footer of the letter says on every page.
String _withoutLetterFooter(String footer) => footer
    .split('\n')
    .where((line) => !line.contains('{{ insurance }}') && !line.contains('{{ special_mentions }}'))
    .join('\n');

/// [resolveLayoutXml] with the app's words and the owner's BANDS
/// counted as a design: a kind the owner customised keeps rendering
/// through its bands.
String? resolveLayoutXmlFor({
  required InvoicePdfTemplate template,
  required String kindId,
  required bool letterStandard,
  required AppLocalizations l10n,
  int reminderLevels = 9,
  String countryCode = 'FR',
}) {
  final kind = reportKindById(kindId, reminderLevels: reminderLevels);
  final bandsDesigned = kind != null && bandsOf(template, kind).hasBands;
  final resolved = resolveLayoutXml(
    template: template,
    kindId: kindId,
    letterStandard: letterStandard,
    bandsDesigned: bandsDesigned,
    // #2362 -- a seller whose country's gate says sales tax speaks of a
    // subtotal and a sales tax, never of VAT.
    strings: _letterStringsOf(l10n,
        salesTax: ActiveTaxReference.isInstalled &&
            (ActiveTaxReference.current.gateOf(countryCode)?.salesTaxMode ??
                false)),
    countryCode: countryCode,
  );
  if (resolved == null || template.layoutFor(kindId) != null ||
      kind == null || letterHasOwnBody(kindId)) {
    return resolved;
  }
  // The letter is a frame for the other kinds: use the complete content of
  // the bands, including reminder wording, pending payments and usage
  // detail, in the standard postal frame. The header of the bands stays
  // out, so the line under the title says whom and when.
  final bands = defaultBandsForDoc(kindId, l10n);
  final label = reportKindLabel(l10n, kind);
  // an order is headed by its own kind, as its bands are
  final heading = switch (kind.document) {
    ReportDocument.order => orderHeading(label),
    // a member's prices name themselves, as in the bands
    ReportDocument.agreement => agreementTitle,
    _ => label,
  };
  final content = '## $heading\n'
      '${_underTitle(reminder: kind.isReminder)}\n'
      '${kind.document == ReportDocument.status ? '{{ status_from }} – {{ status_to }}' : ''}'
      '\n\n${bands.body}\n\n${_withoutLetterFooter(bands.footer)}';
  final body = content.replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  return resolved.replaceFirst(
    RegExp(r'<body y="90mm">[\s\S]*?</body>'),
    '<body y="90mm"><markup>$body</markup></body>');
}
