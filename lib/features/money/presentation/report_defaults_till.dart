// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- the built-in bands of the till's receipt and its day report, for a business that edits them as bands: the
// copy's mark, the business, the title and the time, each line with its amount, the tax and the total, the tenders and
// the change, the customer's note (#4583), the tax by VAT rate (#4373), and the thanks. The words arrive in the data (tillReportData); the roll's default positioned layout
// (report_till_layouts.dart) is what prints when the business designed nothing.
import '../domain/invoice_pdf_template.dart';

ReportBands tillReportBands() => const ReportBands(
  header:
      '{% if receipt_copy != "" %}# {{ receipt_copy }}\n{% endif %}'
      '## {{ workspace }}\n> {{ receipt_title }}\n> {{ issued }}\n'
      '{% if receipt_customer != "" %}> {{ receipt_customer }}\n{% endif %}'
      '{% if receipt_seller != "" %}> {{ receipt_seller }}\n{% endif %}---',
  continuation: '{{ workspace }} — {{ receipt_title }}\n---',
  body:
      '{% for line in lines %}{{ line.label }}{% if line.detail != "" %} · {{ line.detail }}{% endif %}'
      ' | {{ line.amount }}\n{% endfor %}'
      '---\n{{ receipt_tax_label }} | {{ receipt_tax }}\n'
      '{% for t in receipt_tax_split %}{{ t.label }} | {{ t.amount }}\n{% endfor %}'
      '**{{ receipt_total_label }}** | **{{ total }}**\n'
      '{% for t in receipt_tenders %}{{ t.label }} | {{ t.amount }}\n{% endfor %}'
      '{% if receipt_change != "" %}{{ receipt_change_label }} | {{ receipt_change }}\n{% endif %}'
      '{% if receipt_note != "" %}\n{{ receipt_note }}\n{% endif %}',
  footer: '{% if receipt_footer != "" %}> {{ receipt_footer }}{% endif %}',
);
