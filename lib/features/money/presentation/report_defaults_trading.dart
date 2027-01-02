// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307, #4166 — the built-in bands of the documents a business sends in
// trading: the purchase order to a supplier and the quote to a customer. The
// purchase order's: the space's letterhead, the
// supplier, the order's number and dates, its lines and totals. With the
// letter standard on, the positioned letter layout wins
// (report_letter_layouts.dart).
import 'package:meta/meta.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_kind.dart';
import '../domain/report_order_heading.dart';
import 'report_defaults_stock_expiry.dart';
import 'report_defaults_till.dart';
import 'report_letter_blocks.dart';

// #4861 -- the addresses read at the size of the lines under them, the total row is bold by its own markup (`= `), and
// the footer names who issued the document only where that is not the business itself.
const _signedFooter = '> {{ workspace }}{% if issued_by != "" and issued_by != workspace %} · {{ issued_by }}{% endif %}';

@visibleForTesting
ReportBands purchaseOrderBands(AppLocalizations l10n) {
  final title = l10n.reportDocPurchaseOrder;
  final issuedLine = l10n.invoicePdfIssuedOnDate('{{ issued }}');
  return ReportBands(
    header:
        '# {{ workspace }}\n{{ workspace_address }}\n${reportSellerNumbers(l10n)}\n---\n'
        '{{ client_name }}\n{{ client_address }}\n---\n'
        '# $title {{ number }}\n> $issuedLine'
        '{% if expected_on != "" %} · '
        "${l10n.reportExpectedDeliveryDate('{{ expected_on }}')}{% endif %}",
    continuation: '{{ workspace }} — $title {{ number }}\n---',
    body:
        '{% for line in lines %}{{ line.label }} · {{ line.qty }} × '
        '{{ line.unit_price }} | {{ line.amount }}\n{% endfor %}'
        '---\n{% if net_total != "" %}${l10n.vatPdfNet} | {{ net_total }}\n{% endif %}'
        '{% if has_vat %}${l10n.vatPdfVat} | {{ vat_total }}\n{% endif %}'
        '= ${l10n.reportColTotal} | {{ total }}\n'
        '{% if note != "" %}\n{{ note }}\n{% endif %}',
    footer: _signedFooter,
  );
}

/// #4166 — a quote's bands: the letterhead, the customer, the reference
/// (never an invoice number), its date and validity, its lines and totals.
ReportBands _quoteBands(AppLocalizations l10n) {
  final title = l10n.reportDocQuote;
  final issuedLine = l10n.invoicePdfIssuedOnDate('{{ issued }}');
  return ReportBands(
    header:
        '# $reportSellerName\n{{ workspace_address }}\n${reportSellerNumbers(l10n)}\n---\n'
        '{{ client_name }}\n{{ client_address }}\n---\n'
        '# $title {{ number }}\n> $issuedLine · '
        "${l10n.quoteValidUntil('{{ valid_until }}')}"
        '{% if purchase_order != "" %}\n> ${l10n.invoicePdfPurchaseOrder} {{ purchase_order }}{% endif %}'
        '{% if buyer_reference != "" %}\n> ${l10n.invoicePdfBuyerReference} {{ buyer_reference }}{% endif %}'
        "{% if delivery_term != nil and delivery_term != \"\" %}\n> ${l10n.handoverTermLine('{{ delivery_term }}')}{% endif %}",
    continuation: '{{ workspace }} — $title {{ number }}\n---',
    // the lines with their taxes, then the total: two blocks of rows
    body: [
        // #4996 -- each line under its number
        // every amount of a line before tax, as its column says; the tax stands under them
        '= ${l10n.invoicePdfDescription} | ${l10n.reportColQty} | ${reportNetColumn(l10n.reportColUnitNet, l10n.reportColUnitPrice)} | ${reportNetColumn(l10n.reportColLineNet, l10n.reportColTotal)}\n'
        '{% for line in lines %}{% if line.no != "" %}{{ line.no }} {% endif %}{{ line.label }} | {{ line.qty }} | '
        '{{ line.unit_net }} | {{ line.amount }}\n{% endfor %}'
        '---\n${reportTaxLines(l10n)}',
        '= ${reportGrossTotal(l10n)} | {{ total }}\n'
        '{% if note != "" %}\n{{ note }}\n{% endif %}'
        // #4715 -- the payment clauses of the terms the quote names, else the customer's
        '{% if payment_terms != "" %}\n> {{ payment_terms }}\n{% endif %}'
        '{% if escompte != "" %}> {{ escompte }}\n{% endif %}'
        '{% if late_penalty != "" %}> {{ late_penalty }}\n{% endif %}'
        '{% if recovery_indemnity != "" %}> {{ recovery_indemnity }}\n{% endif %}',
    ].join(),
    footer: _signedFooter,
  );
}

/// #4623 — an order confirmation's bands: the letterhead, the customer, the order's reference and dates (the ship day
/// too), the quote it came from, its lines with their list price when it was reduced, their own days and totals, the payment clauses of the terms it names.
ReportBands _orderBands(AppLocalizations l10n) {
  final title = orderHeading(l10n.reportDocOrder);
  return ReportBands(
    header:
        '# {{ workspace }}\n{{ workspace_address }}\n${reportSellerNumbers(l10n)}\n---\n'
        '{{ client_name }}\n{{ client_address }}\n---\n'
        "# $title {{ number }}\n> ${l10n.orderOrderedOnLine('{{ ordered }}')}"
        "{% if wanted != \"\" %} · ${l10n.orderWantedBy('{{ wanted }}')}{% endif %}"
        "{% if shipped != \"\" %} · ${l10n.orderShipsOn('{{ shipped }}')}{% endif %}"
        "{% if purchase_order != \"\" %}\n> ${l10n.invoicePdfPurchaseOrder} {{ purchase_order }}{% endif %}"
        "{% if origin_quote != \"\" %}\n> ${l10n.orderFromQuote('{{ origin_quote }}')}{% endif %}"
        "{% if order_discount != nil and order_discount != \"\" %}\n> ${l10n.orderDiscountLine('{{ order_discount }}')}{% endif %}"
        "{% if handover != nil and handover != \"\" %}\n> {{ handover }}{% endif %}"
        "{% if ship_to != nil and ship_to != \"\" %}\n> {{ ship_to }}{% endif %}"
        "{% if delivery_term != nil and delivery_term != \"\" %}\n> ${l10n.handoverTermLine('{{ delivery_term }}')}{% endif %}",
    continuation: '{{ workspace }} — $title {{ number }}\n---',
    body:
        // #4996 -- each line under its number, with its own days when the order's do not stand for them
        '{% for line in lines %}{% if line.no != "" %}{{ line.no }} {% endif %}{{ line.label }} · {{ line.qty }} × '
        '{{ line.unit_price }}{% if line.list_price != nil and line.list_price != "" %} (${l10n.linePriceList} {{ line.list_price }}'
        '{% if line.discount != "" %}, −{{ line.discount }}{% endif %}){% endif %}{% if line.wanted != "" %} · ${l10n.orderWantedBy('{{ line.wanted }}')}{% endif %}'
        '{% if line.shipped != "" %} · ${l10n.orderShipsOn('{{ line.shipped }}')}{% endif %} | {{ line.amount }}\n'
        '${_yourArticle(l10n)}{% endfor %}'
        '---\n${l10n.vatPdfNet} | {{ net_total }}\n'
        '{% if has_vat %}{% for v in vat %}${l10n.vatPdfVat} {{ v.rate }} | '
        '{{ v.amount }}\n{% endfor %}{% endif %}'
        '= ${l10n.reportColTotal} | {{ total }}\n'
        '{% if note != "" %}\n{{ note }}\n{% endif %}'
        '{% if payment_terms != "" %}\n> {{ payment_terms }}\n{% endif %}'
        '{% if escompte != "" %}> {{ escompte }}\n{% endif %}'
        '{% if late_penalty != "" %}> {{ late_penalty }}\n{% endif %}'
        '{% if recovery_indemnity != "" %}> {{ recovery_indemnity }}\n{% endif %}',
    footer: _signedFooter,
  );
}

/// #4561 — a delivery note's bands: the letterhead, the customer, the date and the document the goods were sold on,
/// each line with what this delivery took and what is left of it. No price: the note goes with the goods.
ReportBands _deliveryNoteBands(AppLocalizations l10n) {
  final title = l10n.reportDocDeliveryNote;
  return ReportBands(
    header:
        '# {{ workspace }}\n{{ workspace_address }}\n${reportSellerNumbers(l10n)}\n---\n'
        '{{ client_name }}\n{{ client_address }}\n---\n'
        "# $title\n> ${l10n.deliveryNoteDeliveredOn('{{ delivered }}')} · ${l10n.deliveryNoteFor('{{ source }}')}"
        "{% if ship_to != nil and ship_to != \"\" %}\n> {{ ship_to }}{% endif %}"
        "{% if carrier != nil and carrier != \"\" %}\n> {{ carrier }}{% endif %}"
        "{% if tracking_code != nil and tracking_code != \"\" %}\n> {{ tracking_code }}{% endif %}",
    continuation: '{{ workspace }} — $title {{ source }}\n---',
    body:
        '{% for line in lines %}{{ line.label }} | {{ line.qty }} · '
        "${l10n.deliveryNoteLeft('{{ line.left }}')}\n"
        '${_yourArticle(l10n)}'
        // the lots and pieces that left, under the line they are of
        '{% if line.tracked != nil and line.tracked != "" %}> {{ line.tracked }}\n{% endif %}{% endfor %}',
    footer: _signedFooter,
  );
}

/// Under a line of an order or a note: the customer's own code for its article. Nothing where it has none.
String _yourArticle(AppLocalizations l10n) =>
    '{% if line.your_article != nil and line.your_article != "" %}> ${l10n.orderLineYourArticle('{{ line.your_article }}')}\n{% endif %}';

/// The bands of the trading document [docId].
ReportBands tradingDocumentBands(String docId, AppLocalizations l10n) =>
    switch (ReportDocument.fromId(docId)) {
      ReportDocument.quote => _quoteBands(l10n),
      ReportDocument.order => _orderBands(l10n), // #4623
      ReportDocument.deliveryNote => _deliveryNoteBands(l10n),
      ReportDocument.stockExpiry => stockExpiryBands(l10n),
      ReportDocument.tillReceipt || ReportDocument.tillDayReport => tillReportBands(), // #4481
      _ => purchaseOrderBands(l10n),
    };
