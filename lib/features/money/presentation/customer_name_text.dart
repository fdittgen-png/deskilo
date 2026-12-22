// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A row, a field or a sentence that names somebody is never blank: whoever has
// no name yet is said to have none.
import '../../../l10n/app_localizations.dart';
import '../domain/billing_customer.dart';

/// [name], or that the customer has none.
String customerNameText(AppLocalizations l10n, String? name) =>
    name == null || name.trim().isEmpty ? l10n.customerWithoutName : name;

/// What lists and headings call [party].
String billingPartyNameText(AppLocalizations l10n, BillingParty party) => customerNameText(l10n, party.displayName);
