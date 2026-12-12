// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4833 -- the examples under the legal identity's fields are those of the business's own country: a French trade
// register line and the French export's default VAT account mean nothing to a business in Germany. The country's
// add-on gives the register example; the default VAT account is the FEC export's, so its hint follows the country
// whose chart that format posts to.
import '../../../../core/jurisdiction/installed_accounting_formats.dart';
import '../../../../core/jurisdiction/installed_legal_forms.dart';
import '../../../../l10n/app_localizations.dart';

/// The example under the trade register field for a business in [country].
String registrationHintOf(AppLocalizations l10n, String country) => switch (installedRegistrationExample(country)) {
  '' => l10n.invoiceLegalRegistrationHintOther,
  final example => l10n.invoiceLegalRegistrationHint(example),
};

/// What the VAT account field says for a business in [country]: only the FEC export has a default account.
String vatAccountHintOf(AppLocalizations l10n, String country) =>
    country.trim().toUpperCase() == accountingFormatOf('fec').chartCountry
        ? l10n.vatAccountHint
        : l10n.vatAccountHintOther;
