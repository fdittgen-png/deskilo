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
  // Row 1 of the facture layout (#482): brand left, document title +
  // reference/date block right.
  final brandRow =
      '''
:::
# {{ workspace }}
{% if seller_legal_form != "" %}> {{ seller_legal_form }}{% endif %}
|||
## $title
{{ number }}
> ${l10n.invoicePdfIssuedOn} {{ issued }}{% if issued_by != "" %} · {{ issued_by }}{% endif %}
{% if due_date != "" %}> ${l10n.invoicePdfDueOn} {{ due_date }}
{% endif %}{% if purchase_order != "" %}> ${l10n.invoicePdfPurchaseOrder} {{ purchase_order }}
{% endif %}{% if buyer_reference != "" %}> ${l10n.invoicePdfBuyerReference} {{ buyer_reference }}
{% endif %}{% if delivery_term != nil and delivery_term != "" %}> ${l10n.handoverTermLine('{{ delivery_term }}')}
{% endif %}
{% if replaces != "" %}> ${l10n.invoicePdfReplaces} {{ replaces }}{% endif %}
:::''';
  // Row 2: seller coordinates left, client box right.
  final addressRow =
      '''
:::
{{ workspace }}
> {{ workspace_address }}
{% if seller_registration != "" %}> {{ seller_registration }}{% endif %}
{% if seller_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ seller_vat_id }}{% endif %}
|||
${l10n.invoicePdfBilledTo}
{{ member }}
{% if client_address != "" %}> {{ client_address }}{% endif %}
{% if client_legal_id != "" %}> {{ client_legal_id }}{% endif %}
{% if client_member_number != "" %}> ${l10n.memberNumberLabel}: {{ client_member_number }}{% endif %}
{% if client_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ client_vat_id }}{% endif %}
> {{ period }}
:::''';
  // The line table with its column headers, then the right-aligned
  // totals block (empty first column pushes it right, like the model).
  final lineTable =
      '= ${l10n.invoicePdfDescription} | ${l10n.reportColUnitPrice} | ${l10n.reportColQty} | ${l10n.reportColTotal}\n'
      '{% for line in lines %}{{ line.label }}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %} | {{ line.unit_price }} | {{ line.qty }} | {{ line.amount }}\n'
      '{% endfor %}';
  final totalsBlock =
      '''
:::
|||
${l10n.vatPdfNet} | {{ net_total }}
{% if has_vat %}{% for v in vat %}${l10n.vatPdfVat} {{ v.rate }} | {{ v.amount }}
{% endfor %}{% endif %}${reportBalanceLines(l10n)}
:::''';
  // #5220 -- the payment terms are said once, in the legal footer every preset carries: never again here.
  const mentions = '''
{% if exemption_reason != "" %}> {{ exemption_reason }}
{% endif %}{% if vat_exigibility_mention != "" %}> {{ vat_exigibility_mention }}{% endif %}''';
  switch (style) {
    case ReportPresetStyle.simple:
      return ReportBands(
        header:
            '''
$brandRow
---
$addressRow''',
        body:
            '''
{% for line in lines %}{{ line.label }}{% if line.vat_rate != "" %} · ${l10n.vatPdfVat} {{ line.vat_rate }}{% endif %} | {{ line.amount }}
{% endfor %}---
$totalsBlock
$mentions''',
        footer: reportLegalFooter(l10n),
      );
    case ReportPresetStyle.verbose:
      return ReportBands(
        header:
            '''
$brandRow
---
$addressRow''',
        body:
            '''
= ${l10n.invoicePdfDescription} | ${l10n.reportColUnitPrice} | ${l10n.reportColQty} | ${l10n.vatPdfNet} | ${l10n.vatPdfVat} | ${l10n.reportColTotal}
{% for line in lines %}{{ line.label }}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %} | {{ line.unit_price }} | {{ line.qty }} | {{ line.net }} | {{ line.vat_rate }} | {{ line.amount }}
{% endfor %}---
:::
|||
${l10n.invoicePdfCharges} | {{ charges }}
${l10n.invoicePdfPayments} | {{ payments }}
${l10n.vatPdfNet} | {{ net_total }}
{% if has_vat %}{% for v in vat %}${l10n.vatPdfVat} {{ v.rate }} | {{ v.amount }}
{% endfor %}${l10n.vatPdfVat} | {{ vat_total }}
{% endif %}${reportBalanceLines(l10n)}
:::
$mentions''',
        footer: reportLegalFooter(l10n),
      );
    case ReportPresetStyle.formal:
      return ReportBands(
        header:
            '''
:::
{{ workspace }}
{% if seller_legal_form != "" %}> {{ seller_legal_form }}{% endif %}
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
        header:
            '''
$brandRow
---
$addressRow''',
        body:
            '''
$lineTable---
$totalsBlock
$mentions''',
        footer: reportLegalFooter(l10n),
      );
  }
}
