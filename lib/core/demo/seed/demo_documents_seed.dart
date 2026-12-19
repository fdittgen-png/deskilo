// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3964 — the documents of the reference business: the invoice template the
// owner saved (a letterhead with the business's name and address, the invoice
// lines with their amounts in euros, and a footer that quotes the owner's own
// thank-you text), the address window of the French envelope stock, the
// positioned layout of the usage statement, and the owner's texts. An issued
// Demo invoice prints with it; the Demo's documents stay in euros and in the
// language they were issued in.
import 'package:deskilo/features/money/domain/address_window.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';

import '../data/demo_money.dart';

/// The thank-you the footer quotes (`{{ text.thanks }}`).
const _thanks = 'Merci de votre confiance, Atelier du Marché.';

/// Saves the invoice template of the reference business.
void seedDemoInvoiceTemplate(DemoMoney money) {
  money.pdfTemplate = InvoicePdfTemplate(
    // #4861 -- the seller's identification, the dates, each line with its VAT, the totals by rate: what an invoice states
    header:
        '# {{ workspace }}\n{{ workspace_address }}\n'
        '{% if seller_registration != "" %}> {{ seller_registration }}\n{% endif %}'
        '{% if seller_vat_id != "" %}> TVA {{ seller_vat_id }}{% endif %}',
    body:
        '## Facture {{ number }}\n'
        '> Émise le {{ issued }}{% if due_date != "" %} · à payer avant le {{ due_date }}{% endif %}\n'
        '{{ member }}\n---\n'
        '{% for line in lines %}{{ line.label }}{% if line.vat_rate != "" %} · TVA {{ line.vat_rate }}{% endif %}'
        ' | {{ line.amount }}\n{% endfor %}---\n'
        'Total HT | {{ net_total }}\n'
        '{% if has_vat %}{% for v in vat %}TVA {{ v.rate }} | {{ v.amount }}\n{% endfor %}{% endif %}'
        '= Total TTC | {{ total }}',
    footer: '{% if payment_terms != "" %}> {{ payment_terms }}\n{% endif %}{{ text.thanks }}',
    addressWindow: AddressWindow.right,
    layouts: {'usage': defaultLetterLayoutXml('usage', const LetterStrings())},
    texts: const {'thanks': _thanks},
  );
}
