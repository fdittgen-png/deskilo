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
{% if seller_registration != "" %}> {{ seller_registration }}{% endif %}
{% if seller_vat_id != "" %}> ${l10n.legalIdentityVatId}: {{ seller_vat_id }}{% endif %}''';

/// The statutory payment-clause footer every invoice-like document must
/// carry: payment terms + escompte, penalty + recovery indemnity, then
/// the optional insurance and special-regime mentions.
String reportLegalFooter(AppLocalizations l10n) => '''
> {{ payment_terms }}{% if escompte != "" %} — {{ escompte }}{% endif %}
{% if late_penalty != "" %}> {{ late_penalty }}{% endif %}
{% if recovery_indemnity != "" %}> {{ recovery_indemnity }}{% endif %}
{% if insurance != "" %}> {{ insurance }}{% endif %}
{% if special_mentions != "" %}> {{ special_mentions }}{% endif %}''';

/// #4892 — the bottom line of an invoice or a reminder: the total as the
/// balance due, or, once something was paid or credited, the invoice total,
/// what was credited and paid, and what remains to pay
/// (`invoiceBalanceData`). Nothing paid, it renders as it always did.
String reportBalanceLines(AppLocalizations l10n) => '''{% if remaining_to_pay != "" %}${l10n.billInvoiceTotal} | {{ total }}{% unless total contains currency %}{{ ' ' | append: currency }}{% endunless %}
{% if credited != "" %}${l10n.billInvoiceCredited} | {{ credited }}
{% endif %}{% if paid_so_far != "" %}${l10n.billInvoicePaid} | {{ paid_so_far }}
{% endif %}= ${l10n.billInvoiceRemaining} | {{ remaining_to_pay }}{% unless remaining_to_pay contains currency %}{{ ' ' | append: currency }}{% endunless %}{% else %}= ${l10n.invoiceBalance} | {{ total }}{% unless total contains currency %}{{ ' ' | append: currency }}{% endunless %}{% endif %}''';
