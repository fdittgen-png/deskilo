// SPDX-License-Identifier: AGPL-3.0-or-later
// Professional variants keep the kind's full data sections. Presentation
// never manufactures tax, settlement or contractual facts.
import '../../../l10n/app_localizations.dart';
import '../domain/book_reports.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_kind.dart';
import 'report_defaults_letters.dart' show agreementTitle;
import 'report_kind_labels.dart';

ReportBands professionalReportBands({
  required ReportKind kind,
  required ReportBands content,
  required AppLocalizations l10n,
}) {
  // Invoices already have their own identity/date/tax sections; preserve
  // them rather than replacing them with a generic management header.
  if (kind.slot is ReportRootSlot ||
      kind.slot is ReportProformaSlot ||
      kind.isReminder ||
      bookReportKinds.contains(kind.id) ||
      switch (kind.document) {
        // #4166 — a quote states its own reference, date and validity.
        ReportDocument.vatDeclaration ||
        ReportDocument.quote ||
        // #4623 — an order confirmation states its own reference and dates.
        ReportDocument.order ||
        // a purchase order states its supplier, its own number and its dates.
        ReportDocument.purchaseOrder ||
        // #4561 — a delivery note states its own date and the document it delivers.
        ReportDocument.deliveryNote ||
        // a customer's statements name the customer, the day or the period themselves.
        ReportDocument.customerStatement ||
        ReportDocument.customerStatementPeriod ||
        ReportDocument.biAnalytics ||
        ReportDocument.workspaceConfiguration ||
        ReportDocument.bankReconciliation ||
        // #4481 — the till's documents carry their own header, as the roll prints it.
        ReportDocument.tillReceipt ||
        ReportDocument.tillDayReport => true,
        _ => false,
      }) {
    return content;
  }
  // a member's prices name themselves: an agreement, or a price overview while nothing is agreed
  final title = kind.document == ReportDocument.agreement ? agreementTitle : reportKindLabel(l10n, kind);
  return ReportBands(
    header:
        '''
## {{ workspace }}
> {{ workspace_address }}
{% if seller_registration != nil and seller_registration != "" %}> {{ seller_registration }}{% endif %}
{% if seller_vat_id != nil and seller_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ seller_vat_id }}{% endif %}
---
# $title
{% if member != "" %}{{ member }}{% endif %}
{% if client_address != "" %}> {{ client_address }}{% endif %}
{% if period != "" %}> {{ period }}{% endif %}
{% if issued != "" %}> ${l10n.invoicePdfIssuedOn} {{ issued }}{% endif %}
{% if vat_period != nil and vat_period != "" %}> {{ vat_period }}{% endif %}
{% if vat_basis_note != nil and vat_basis_note != "" %}> {{ vat_basis_note }}{% endif %}
{% if status_from != nil and status_from != "" %}> {{ status_from }} – {{ status_to }}{% endif %}
{% if coa_chart_name != nil and coa_chart_name != "" %}> {{ coa_chart_name }} ({{ coa_chart_code }}) · {{ country }}{% endif %}''',
    body: content.body,
    // Operational summaries and badge sheets must not request payment
    // or claim statutory late-payment penalties merely by sharing a style.
    footer: switch (kind.document) {
      ReportDocument.agreement ||
      ReportDocument.coa ||
      ReportDocument.badges ||
      ReportDocument.spaceCodes => content.footer,
      _ => '> {{ workspace }}\n> {{ workspace_address }}',
    },
    continuation: content.continuation,
  );
}
