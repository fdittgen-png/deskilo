// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the shipped reminder letters: level 1 the friendly one, higher levels firmer and numbered, in four presets.
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf_template.dart';
import 'report_letter_blocks.dart';
import 'report_preset_style.dart';

String _reminderTitle(int level, AppLocalizations l10n) => level <= 1
    ? (l10n.reminderPdfTitleFriendly)
    : l10n.reminderPdfTitleLevel(level);

String _reminderOpening(int level, AppLocalizations l10n) => level <= 1
    ? (l10n.reminderPdfOpeningFriendly)
    : (l10n.reminderPdfOpeningFirm);

/// The letter for reminder [level] (1-based) in [style].
ReportBands reminderPresetBands(
  int level,
  AppLocalizations l10n,
  ReportPresetStyle style,
) {
  final title = _reminderTitle(level, l10n);
  final opening = _reminderOpening(level, l10n);
  // The day it was due and how late it is; then the day to pay by and the account, under the amount.
  final due =
      '{% if due_date != nil and due_date != "" %}${l10n.invoicePdfDueOn} {{ due_date }}{% if days_late_text != "" %} · {{ days_late_text }}{% endif %}{% endif %}';
  final payBy =
      '${reportBalanceLines(l10n)}\n'
      '{% if new_deadline != nil and new_deadline != "" %}${l10n.reminderPdfNewDeadline('{{ new_deadline }}')}\n{% endif %}'
      '{% if iban != nil and iban != "" %}$reportBankLine{% endif %}';
  final invoiceRecap =
      '''
## ${l10n.invoicePdfTitle}
{{ number }} · ${l10n.invoicePdfIssuedOn} {{ issued }} | {{ total }}
> {{ days_open_text }} · ${l10n.reminderPdfLevelLabel} {{ reminder_level }}
$due''';
  final closing = '> ${l10n.reminderPdfClosing}';
  // A reminder cites the statutory late-payment clauses (#480) — on the
  // firm levels they are the point of the letter.
  // Guarded (#484): an association prints none of these by default.
  const clauses =
      '{% if late_penalty != "" %}> {{ late_penalty }}\n{% endif %}'
      '{% if recovery_indemnity != "" %}> {{ recovery_indemnity }}\n{% endif %}';
  switch (style) {
    case ReportPresetStyle.simple:
      return ReportBands(
        header: '# $title',
        body: '''
{{ member }} — {{ number }} ({{ issued }})
> {{ days_open_text }}
$due
$payBy''',
        footer: '$clauses\n$closing',
      );
    case ReportPresetStyle.verbose:
      return ReportBands(
        header:
            '''
# $title
${reportSellerBlock(l10n)}
> {{ reminder_date }}
---''',
        body:
            '''
{{ member }},
{% if client_address != "" %}> {{ client_address }}{% endif %}

$opening

$invoiceRecap
---
> {{ payment_terms }}
$clauses
$payBy''',
        footer: closing,
      );
    case ReportPresetStyle.formal:
      return ReportBands(
        header:
            '''
${reportSellerBlock(l10n)}

{{ member }}
{% if client_address != "" %}> {{ client_address }}{% endif %}

> {{ reminder_date }}''',
        body:
            '''
## ${l10n.reportSubjectLine(l10n.titleDashDetail(title, '${l10n.invoicePdfTitle} {{ number }}'))}

{{ member }},

$opening

{{ number }} · {{ issued }} | {{ total }}
$due
---
$clauses
$payBy''',
        footer:
            '''
$closing

${l10n.reportRegards},
{{ workspace }}''',
      );
    case ReportPresetStyle.classic:
      return ReportBands(
        header:
            '''
# $title
${reportSellerBlock(l10n)}
> {{ reminder_date }}
---''',
        body:
            '''
{{ member }},

$opening

$invoiceRecap
---
$clauses
$payBy''',
        footer: closing,
      );
  }
}
