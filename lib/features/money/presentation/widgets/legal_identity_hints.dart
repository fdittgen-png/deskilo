// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4833 -- the examples under the legal identity's fields are those of the business's own country: a French trade
// register line and the French export's default VAT account mean nothing to a business in Germany.
import '../../../../l10n/app_localizations.dart';

/// The example under the trade register field for a business in [country].
String registrationHintOf(AppLocalizations l10n, String country) => switch (country.toUpperCase()) {
  'FR' => l10n.invoiceLegalRegistrationHint,
  'DE' => l10n.invoiceLegalRegistrationHintDe,
  _ => l10n.invoiceLegalRegistrationHintOther,
};

/// What the VAT account field says for a business in [country]: only the French export has a default account.
String vatAccountHintOf(AppLocalizations l10n, String country) =>
    country.toUpperCase() == 'FR' ? l10n.vatAccountHint : l10n.vatAccountHintOther;
