// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the per-member letters (#476, #494) and the workspace documents (#873, #878, #934): the statement, the agreement, the payments, the status, the consumption and VAT reports, the workspace report, and the letter shape they share.
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf_template.dart';
import 'report_letter_blocks.dart';
import 'report_preset_style.dart';

/// The built-in member-statement document (#476) as editable bands —
/// the CLASSIC preset.
ReportBands defaultStatementBands(AppLocalizations l10n) =>
    statementPresetBands(l10n, ReportPresetStyle.classic);

/// What the month's bill lists, in every [ReportPresetStyle]: its charges with the half-days they cover, each service,
/// day package, open position and payment, the balance with how it stands, and what is on an invoice of its own.
/// A section without a row leaves its title out; a statement without these lists prints its lines alone.
String _billRows(AppLocalizations l10n) {
  String section(String title, String list, {String note = ''}) =>
      '{% for row in $list %}{% if forloop.first %}## $title\n${note.isEmpty ? '' : '> $note\n'}{% endif %}'
      '{{ row.label }} | {{ row.amount }}\n{% endfor %}';
  return [
    '{% for line in lines %}{% unless line.listed %}{% if forloop.first %}= {% endif %}'
        '{{ line.label }} | {{ line.signed }}\n{% endunless %}'
        '{% if forloop.first and entitlement != "" %}> {{ entitlement }}\n{% endif %}{% endfor %}',
    section(l10n.billServices, 'services'),
    '{% if services_total != "" %}= ${l10n.billServicesTotal} | {{ services_total }}\n{% endif %}',
    section(l10n.billPackages, 'packages'),
    section(l10n.billOpenPositions, 'open_positions', note: l10n.billPendingBadge),
    section(l10n.billPaymentsCredits, 'payments_credits'),
    '---\n',
    '{% if credited != "" %}${l10n.billInvoiceCredited} | | {{ credited }}\n{% endif %}',
    '{% if paid_so_far != "" %}${l10n.billInvoicePaid} | | {{ paid_so_far }}\n{% endif %}',
    '{% if balance_amount != "" %}= ${l10n.bookReportBalance} | {{ balance_state }} | {{ balance_amount }}\n'
        '{% else %}= ${l10n.bookReportBalance} | {{ total }}\n{% endif %}',
    '{% if balance_note != "" %}> {{ balance_note }}\n{% endif %}',
    section(l10n.billInvoicedSeparately, 'invoiced_separately'),
  ].join();
}

/// The strip on every page of a bill after the first: whose bill it is, and of which month.
String _billContinuation(AppLocalizations l10n) =>
    l10n.billPdfContinuation('{{ workspace }}', l10n.billPdfTitle, '{{ member }}', '{{ period }}');

/// The member statement in [style].
ReportBands statementPresetBands(
  AppLocalizations l10n,
  ReportPresetStyle style,
) {
  final rows = _billRows(l10n);
  final continuation = _billContinuation(l10n);
  switch (style) {
    case ReportPresetStyle.simple:
      return ReportBands(
        header: '# {{ member }} — {{ period }}',
        body: rows,
        continuation: continuation,
      );
    case ReportPresetStyle.verbose:
      return ReportBands(
        header:
            '''
# ${l10n.billPdfTitle} — {{ period }}
${reportSellerBlock(l10n)}
> {{ member }}
---''',
        body:
            '''
## ${l10n.invoicePdfDescription}
$rows---
${l10n.invoicePdfCharges} | {{ charges }}
${l10n.invoicePdfPayments} | {{ payments }}''',
        continuation: continuation,
      );
    case ReportPresetStyle.formal:
      return ReportBands(
        header:
            '''
${reportSellerBlock(l10n)}

{{ member }}

> {{ period }}''',
        body:
            '''
## ${l10n.reportSubjectLine('${l10n.billPdfTitle} — {{ period }}')}

{{ member }},

$rows''',
        continuation: continuation,
        footer:
            '''
${l10n.reportRegards},
{{ workspace }}''',
      );
    case ReportPresetStyle.classic:
      return ReportBands(
        header:
            '''
# ${l10n.billPdfTitle} — {{ period }}
{{ workspace }}
> {{ member }}
---''',
        body: rows,
        continuation: continuation,
      );
  }
}

/// The FINANCIAL AGREEMENT document (#494) as editable bands.
ReportBands defaultAgreementBands(AppLocalizations l10n) =>
    simpleDocPresetBands(
      l10n,
      ReportPresetStyle.classic,
      agreementTitle,
      subtitle: '{{ member }}',
      content: agreementRows(l10n),
    );

/// The title of a member's prices: an agreement or a price overview, as the document says itself.
const agreementTitle = '{{ document_title }}';

/// The body of the agreement in every [ReportPresetStyle]: the day the prices apply from and the tax they hold, then the
/// three groups, each with its heading while it has a row, and the deal that has not begun yet.
String agreementRows(AppLocalizations l10n) {
  String group(String title, String list, String row) =>
      '{% for row in $list %}{% if forloop.first %}## $title\n{% endif %}$row\n{% endfor %}';
  const priced = '{{ row.label }} | {{ row.amount }}';
  return [
    for (final key in const ['terms_from', 'price_basis', 'terms_discount'])
      '{% if $key != "" %}> {{ $key }}\n{% endif %}',
    group(l10n.ownPricesEveryMonth, 'monthly_prices', priced),
    group(l10n.ownPricesOnUse, 'use_prices', '{{ row.label }} · {{ row.when }} | {{ row.amount }}'),
    group(l10n.ownPricesIncluded, 'included_items', '{{ row.label }}'),
    '{% if next_terms != "" %}\n{{ next_terms }}{% endif %}',
  ].join();
}

/// The MONTHLY PAYMENTS document (#494) as editable bands.
ReportBands defaultPaymentsBands(AppLocalizations l10n) => simpleDocPresetBands(
  l10n,
  ReportPresetStyle.classic,
  l10n.reportDocPayments,
  subtitle: '{{ member }} — {{ period }}',
  // #955 — the period's payments and the balance are two figures;
  // the template names both, and pending payments apart from
  // pending expense submissions.
  totalsLine:
      '= ${l10n.reportPaymentsPeriodTotal} | {{ validated_total }}\n'
      '{% if pending_payments_total != "" %}${l10n.reportPendingPayments} | {{ pending_payments_total }}\n{% endif %}'
      '{% if pending_expenses_total != "" %}${l10n.reportPendingExpenses} | {{ pending_expenses_total }}\n{% endif %}'
      '= ${l10n.bookReportBalance} | {{ total }}',
);

/// The WORKSPACE STATUS (#934): what the workspace invoiced, collected,
/// reimbursed and shared out over a range of months, then the same per
/// member. Owners and admins only; the numbers are the database's.
ReportBands defaultStatusBands(AppLocalizations l10n) => ReportBands(
  header: '''
# {{ workspace }}
> {{ workspace_address }}
> {{ issued }}

## ${l10n.reportDocStatus} — {{ status_from }} → {{ status_to }}''',
  body:
      '''
{% for line in lines %}{{ line.label }} | {{ line.amount }}
{% endfor %}= ${l10n.statusNet} | {{ status_net }}

### ${l10n.statusMembers}
{% for m in status_members %}{{ m.number }} {{ m.name }} ({{ m.pct }} %) | {{ m.invoiced }} / {{ m.paid }}
{% endfor %}''',
  footer: '> {{ workspace }}',
);

/// The CONSUMPTION REPORT (#873): what the month's participation paid
/// for, what was actually consumed, what is left or exceeded — and the
/// records behind the numbers. Sent to the member at month end.
ReportBands usageReportBands(AppLocalizations l10n) => ReportBands(
  header:
      '''
# {{ workspace }}
> {{ workspace_address }}
> {{ issued }}
---
# ${l10n.reportDocUsage}
> {{ member }} — {{ period }}''',
  body:
      '''
{% for line in lines %}{{ line.label }} | {{ line.amount }}
{% endfor %}
{% if usage_overage != "" %}> ${l10n.usageReportOverageLine('{{ usage_overage }}')}{% endif %}

## ${l10n.usageReportRecordsHeading}
{% for r in usage_records %}{{ r.date }} | {{ r.space }} | {{ r.counted }}
{% endfor %}''',
  footer: reportLegalFooter(l10n),
);

/// The VAT REPORT (#878): every position of the period by rate, the
/// subtotals per rate and category, the period totals — what the
/// accountant reconciles against the declaration boxes.
ReportBands vatReportBands(AppLocalizations l10n) => ReportBands(
  header:
      '''
# {{ workspace }}
> {{ workspace_address }}
> {{ issued }}
---
# ${l10n.reportDocVat}
> {{ vat_period }}
> {{ vat_basis_note }}''',
  body:
      '''
## ${l10n.vatReportPositions}
{% for p in vat_positions %}{{ p.number }} · {{ p.date }} · {{ p.customer }}{% if p.reverses != "" %} ⟲ {{ p.reverses }}{% endif %} | {{ p.rate }} {{ p.category }} | {{ p.net }} | {{ p.vat }} | {{ p.gross }}
{% endfor %}
## ${l10n.vatReportByRate}
{% for t in vat_rate_totals %}{{ t.rate }} {{ t.category }} · {{ t.count }} | {{ t.net }} | {{ t.vat }} | {{ t.gross }}
{% endfor %}---
= ${l10n.vatReportTotals} | {{ vat_period_net }} | {{ vat_period_vat }} | {{ vat_period_gross }}''',
  footer: reportLegalFooter(l10n),
);

/// The WORKSPACE REPORT document (#494) as editable bands.
ReportBands defaultWorkspaceBands(AppLocalizations l10n) => ReportBands(
  header: '''
# {{ workspace }}
{% if seller_legal_form != "" %}> {{ seller_legal_form }}{% endif %}
> {{ workspace_address }}
> {{ issued }}
---''',
  body:
      '''
{{ country }} · {{ currency }} · {{ timezone }}
> {{ members_count }} · {{ levels_count }} / {{ offices_count }} / {{ desks_count }} / {{ seats_count }}
> {{ open_days }} · {{ work_hours }}

## ${l10n.reportSectionFeatures}
{% for f in features %}{{ f.label }}
{% endfor %}
## ${l10n.reportSectionPrices}
{% for line in lines %}{{ line.label }} | {{ line.amount }}
{% endfor %}''',
  footer: reportLegalFooter(l10n),
);

/// The shared letter shape of the simple per-member documents (#494):
/// title + recipient, the lines, an optional totals row, the legal
/// footer. [totalsLine] defaults to the plain balance row; [content] stands in place of the lines and the totals.
ReportBands simpleDocPresetBands(
  AppLocalizations l10n,
  ReportPresetStyle style,
  String title, {
  required String subtitle,
  String? totalsLine,
  String? content,
}) {
  final totals = totalsLine ?? '= ${l10n.bookReportBalance} | {{ total }}';
  const rows =
      '{% for line in lines %}'
      '{{ line.label }} | {{ line.amount }}\n{% endfor %}';
  switch (style) {
    case ReportPresetStyle.simple:
      return ReportBands(
        header: '# $title\n$subtitle',
        body: content ?? [rows, totals].join(),
      );
    case ReportPresetStyle.verbose:
      return ReportBands(
        header:
            '''
# $title
${reportSellerBlock(l10n)}
> $subtitle · {{ issued }}
---''',
        body: content ?? '$rows---\n$totals',
        footer: reportLegalFooter(l10n),
      );
    case ReportPresetStyle.formal:
      return ReportBands(
        header:
            '''
${reportSellerBlock(l10n)}

{{ member }}

> {{ issued }}''',
        body:
            '''
## ${l10n.reportSubjectLine(title)}

{{ member }},

${content ?? '$rows---\n$totals'}''',
        footer:
            '''
${l10n.reportRegards},
{{ workspace }}''',
      );
    case ReportPresetStyle.classic:
      return ReportBands(
        header:
            '''
# $title
{{ workspace }}
> $subtitle
> {{ issued }}
---''',
        body: content ?? '$rows---\n$totals',
        footer: reportLegalFooter(l10n),
      );
  }
}
