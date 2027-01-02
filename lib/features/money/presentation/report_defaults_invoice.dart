// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the shipped invoice in its four presets: the facture layout (#480, #482) and its simple, verbose and formal forms.
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf_template.dart';
import 'report_letter_blocks.dart';
import 'report_preset_style.dart';

/// The invoice (and proforma, and credit note) bands in [style].
ReportBands invoicePresetBands(AppLocalizations l10n, ReportPresetStyle style) {
  final title =
      '{% if credit_note %}${l10n.invoicePdfCreditNote}{% elsif proforma %}${l10n.invoicePdfProforma}{% elsif deposit_invoice %}${l10n.invoicePdfDeposit}{% elsif final_invoice %}${l10n.invoicePdfFinal}{% else %}${l10n.invoicePdfTitle}{% endif %}';
  // The letterhead alone stands in the header: an envelope window leaves it 25 mm. A legal form that the name already
  // ends with is not said twice.
  final letterhead = '''
# $reportSellerName
> {{ workspace_address }}
${reportSellerNumbers(l10n)}''';
  // The first lines of the body: what the paper is and its days on the left, each under its name, the customer on the
  // right -- without the address where the window of the envelope shows it.
  final identification =
      '''
:::
## $title
{{ number }}
> ${l10n.invoicePdfIssuedOn} {{ issued }}{% if issued_by != "" %} · {{ issued_by }}{% endif %}
{% if due_date != "" %}> ${l10n.invoicePdfDueOn} {{ due_date }}
{% endif %}{% if period != "" %}> ${l10n.invoicePdfSupplied('{{ period }}')}
{% endif %}{% if purchase_order != "" %}> ${l10n.invoicePdfPurchaseOrder} {{ purchase_order }}
{% endif %}{% if buyer_reference != "" %}> ${l10n.invoicePdfBuyerReference} {{ buyer_reference }}
{% endif %}{% if delivery_term != nil and delivery_term != "" %}> ${l10n.handoverTermLine('{{ delivery_term }}')}
{% endif %}{% if corrected_number != nil and corrected_number != "" %}{% if corrected_issued != "" %}${l10n.invoicePdfCorrectsOf('{{ corrected_number }}', '{{ corrected_issued }}')}{% else %}${l10n.invoicePdfCorrects('{{ corrected_number }}')}{% endif %}{% elsif replaces != "" %}> ${l10n.invoicePdfReplaces} {{ replaces }}{% endif %}
|||
{% if address_window != true %}${l10n.invoicePdfBilledTo}
{{ member }}
{% if client_address != "" %}> {{ client_address }}{% endif %}
{% endif %}{% if client_legal_id != "" %}> {{ client_legal_id }}{% endif %}
{% if client_member_number != "" %}> ${l10n.memberNumberLabel}: {{ client_member_number }}{% endif %}
{% if client_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ client_vat_id }}{% endif %}
:::
---''';
  // The line table with its column headers, every amount before tax as the headers say, then the right-aligned
  // totals block (empty first column pushes it right, like the model).
  final lineTable =
      '= ${l10n.invoicePdfDescription} | ${l10n.reportColQty} | ${reportNetColumn(l10n.reportColUnitNet, l10n.reportColUnitPrice)}{% if vat_lines %} | ${l10n.vatPdfVat}{% endif %} | ${reportNetColumn(l10n.reportColLineNet, l10n.reportColTotal)}\n'
      '{% for line in lines %}$_sourceRow{{ line.label }}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %} | {{ line.qty }} | {{ line.unit_net }}{% if vat_lines %} | {{ line.vat_rate }}{% endif %} | {{ line.net }}\n'
      '{% endfor %}';
  final totalsBlock =
      '''
:::
|||
${reportTaxLines(l10n)}{% if taken_off != nil and taken_off != "" %}${reportGrossTotal(l10n)} | {{ charges }}
${l10n.invoicePdfPayments} | {{ taken_off }}
{% endif %}${_balanceLines(l10n)}
:::''';
  // #5220 -- the payment terms are said once, in the legal footer every preset carries: never again here.
  const mentions = '''
{% if exemption_reason != "" %}> {{ exemption_reason }}
{% endif %}{% if vat_exigibility_mention != "" %}> {{ vat_exigibility_mention }}
{% endif %}{% if iban != "" and credit_note != true %}$reportBankLine{% endif %}''';
  switch (style) {
    case ReportPresetStyle.simple:
      return ReportBands(
        header: letterhead,
        body:
            '''
$identification
{% for line in lines %}$_sourceRow{{ line.label }}{% if line.vat_rate != "" %} · ${l10n.vatPdfVat} {{ line.vat_rate }}{% endif %} | {{ line.net }}
{% endfor %}---
$totalsBlock
$mentions''',
        footer: reportLegalFooter(l10n),
      );
    case ReportPresetStyle.verbose:
      return ReportBands(
        header: letterhead,
        body:
            '''
$identification
= ${l10n.invoicePdfDescription} | ${reportNetColumn(l10n.reportColUnitNet, l10n.reportColUnitPrice)} | ${l10n.reportColQty} | ${l10n.vatPdfNet} | ${l10n.vatPdfVat} | ${l10n.reportColTotal}
{% for line in lines %}{{ line.label }}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %} | {{ line.unit_net }} | {{ line.qty }} | {{ line.net }} | {{ line.vat_rate }} | {{ line.amount }}
{% endfor %}---
$totalsBlock
$mentions''',
        footer: reportLegalFooter(l10n),
      );
    case ReportPresetStyle.formal:
      return ReportBands(
        header:
            '''
:::
$reportSellerName
> {{ workspace_address }}
{% if seller_registration != "" %}> {{ seller_registration }}{% endif %}
{% if seller_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ seller_vat_id }}{% endif %}
|||
{{ member }}
{% if client_address != "" %}> {{ client_address }}{% endif %}
{% if client_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ client_vat_id }}{% endif %}

> {{ issued }}
{% if delivery_term != nil and delivery_term != "" %}> ${l10n.handoverTermLine('{{ delivery_term }}')}{% endif %}
:::''',
        body:
            '''
## ${l10n.reportSubjectLine('$title {{ number }} — {{ period }}')}

{{ member }},

$lineTable---
$totalsBlock
$mentions''',
        footer:
            '''
${reportLegalFooter(l10n)}

${l10n.reportRegards},
{{ issued_by }}''',
      );
    case ReportPresetStyle.classic: // the built-in default, the facture layout.
      return ReportBands(
        header: letterhead,
        body:
            '''
$identification
$lineTable---
$totalsBlock
$mentions''',
        footer: reportLegalFooter(l10n),
      );
  }
}

/// The number of the invoice a group of lines was regrouped from, above the first of them.
const _sourceRow = '{% if line.group != nil and line.group != "" %}> {{ line.group }}\n{% endif %}';

/// The bottom lines of an invoice: its total, or, once something was paid or credited, the total, what was credited and
/// paid, and what remains to pay. Under lines of money the total is what they leave, the balance.
String _balanceLines(AppLocalizations l10n) {
  final total = '{% if taken_off != nil and taken_off != "" %}${l10n.invoiceBalance}{% else %}${reportGrossTotal(l10n)}{% endif %}';
  return '''{% if remaining_to_pay != "" %}$total | {{ total }}
{% if credited != "" %}${l10n.billInvoiceCredited} | {{ credited }}
{% endif %}{% if paid_so_far != "" %}${l10n.billInvoicePaid} | {{ paid_so_far }}
{% endif %}= ${l10n.billInvoiceRemaining} | {{ remaining_to_pay }}{% else %}= $total | {{ total }}{% endif %}''';
}
