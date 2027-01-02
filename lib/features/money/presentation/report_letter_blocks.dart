// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the two blocks every shipped letter shares: the seller's statutory identity and the payment-clause footer.
import '../../../l10n/app_localizations.dart';

/// The seller's statutory identity block, shared by every preset's
/// header: name, legal form & capital, address, trade register and VAT
/// number — each line only when the workspace declared it.
String reportSellerBlock(AppLocalizations l10n) => '''
{{ workspace }}
{% if seller_legal_form != "" %}> {{ seller_legal_form }}{% endif %}
> {{ workspace_address }}
{% if site_name != "" %}> {{ site_name }} — {{ site_address }}{% endif %}
${reportSellerNumbers(l10n)}''';

/// The seller's registration and VAT number under its address, each only
/// when the business has one.
String reportSellerNumbers(AppLocalizations l10n) => '''
{% if seller_registration != "" %}> {{ seller_registration }}{% endif %}
{% if seller_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ seller_vat_id }}{% endif %}''';

/// The statutory payment-clause footer every invoice-like document must
/// carry: payment terms + escompte, penalty + recovery indemnity, then
/// the optional insurance and special-regime mentions.
String reportLegalFooter(AppLocalizations l10n) => '''
{% if payment_terms != "" %}> {{ payment_terms }}{% if escompte != "" %} — {{ escompte }}{% endif %}{% endif %}
{% if late_penalty != "" %}> {{ late_penalty }}{% endif %}
{% if recovery_indemnity != "" %}> {{ recovery_indemnity }}{% endif %}
{% if insurance != "" %}> {{ insurance }}{% endif %}
{% if special_mentions != "" %}> {{ special_mentions }}{% endif %}''';

/// The account a document is paid into, on one line: IBAN and BIC.
const reportBankLine = '> IBAN {{ iban }}{% if bic != "" %} · BIC {{ bic }}{% endif %}';

/// #4892 — the bottom line of an invoice or a reminder: the total as the
/// balance due, or, once something was paid or credited, the invoice total,
/// what was credited and paid, and what remains to pay
/// (`invoiceBalanceData`). Nothing paid, it renders as it always did.
String reportBalanceLines(AppLocalizations l10n) => '''{% if remaining_to_pay != "" %}${l10n.billInvoiceTotal} | {{ total }}
{% if credited != "" %}${l10n.billInvoiceCredited} | {{ credited }}
{% endif %}{% if paid_so_far != "" %}${l10n.billInvoicePaid} | {{ paid_so_far }}
{% endif %}= ${l10n.billInvoiceRemaining} | {{ remaining_to_pay }}{% else %}= ${l10n.invoiceBalance} | {{ total }}{% endif %}''';

/// The seller's name with its legal form beside it, as the law asks of a sole trader; a name that says the form already
/// is printed alone.
const reportSellerName =
    // the blank stands before the tags: one after a tag is dropped, and the line is trimmed where no form follows
    '{{ workspace }} {% if seller_legal_form != "" %}{% unless workspace contains seller_legal_form %}{{ seller_legal_form }}{% endunless %}{% endif %}';

/// The heading of a column of prices: [beforeTax] on a document whose lines carry VAT, which the amounts are stated
/// without, else [plain].
String reportNetColumn(String beforeTax, String plain) => '{% if vat_lines %}$beforeTax{% else %}$plain{% endif %}';

/// The name of a document's total: with its VAT, or the total alone where the lines carry none.
String reportGrossTotal(AppLocalizations l10n) =>
    '{% if vat_lines %}${l10n.invoicePdfTotalGross}{% else %}${l10n.reportColTotal}{% endif %}';

/// The total before tax and each tax under it; nothing on a document without tax, whose total is the one amount.
String reportTaxLines(AppLocalizations l10n) => '''
{% if has_vat %}${l10n.vatPdfNet} | {{ net_total }}
{% for v in vat %}{% if v.caption != nil %}{{ v.caption }}{% else %}${l10n.vatPdfVat} {{ v.rate }}{% endif %} | {{ v.amount }}
{% endfor %}{% endif %}''';
