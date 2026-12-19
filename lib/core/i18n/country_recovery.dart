// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5115 -- what a business reads where a setting depends on its country and
// the app cannot tell which country that is: the stored code as it is, and
// the way forward. Nothing of another country is offered in its place.
import '../../l10n/app_localizations.dart';
import '../country/country_catalog.dart';

/// The recovery for [lookup], or null when there is nothing to recover: a
/// listed country, or no country yet (a business still loading).
String? countryRecoveryText(AppLocalizations l10n, CountryLookup lookup) => switch (lookup) {
      CountryUnknown(:final raw) => l10n.countryUnknownRecovery(raw),
      CountryUnsupported(:final raw) => l10n.countryUnsupportedRecovery(raw),
      CountryKnown() || CountryMissing() => null,
    };
