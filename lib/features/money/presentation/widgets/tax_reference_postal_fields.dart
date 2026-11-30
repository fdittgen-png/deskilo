// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4536 -- the tax reference editor's form of the rows an address is written from: a `postal_country` row names its
// country in each language the app speaks, a `subdivision` row the name its country's post prints.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';

/// The languages a country's name is written in, as the rows hold them.
const _postalNameLanguages = ['en', 'fr', 'de', 'es', 'it'];

/// The texts of the form, from the version copied.
Map<String, String> postalTexts(TaxValue? v) => {
  for (final l in _postalNameLanguages)
    'name_$l': v is PostalCountryValue ? v.names[l] ?? '' : '',
  'subdivision_name': v is SubdivisionValue ? v.name : '',
};

/// The fields' keys and labels of [domain]'s form; empty for the other domains.
List<({String key, String label})> postalFieldsOf(
  AppLocalizations l10n,
  TaxDomain domain,
) => switch (domain) {
  TaxDomain.postalCountry => [
    for (final l in _postalNameLanguages)
      (
        key: 'name_$l',
        label: l10n.taxRefNameInLanguage(localizedLanguageName(l10n, l)),
      ),
  ],
  TaxDomain.subdivision => [
    (key: 'subdivision_name', label: l10n.taxRefSubdivisionName),
  ],
  _ => const [],
};

/// The refusals of the form: every name is written.
FieldErrors postalFieldErrors(
  AppLocalizations l10n,
  TaxDomain domain,
  FormControllers fields,
) => {
  for (final f in postalFieldsOf(l10n, domain))
    if (fields.text(f.key).trim().isEmpty) f.key: l10n.taxRefRequired,
};

/// The value the form stands for.
TaxValue postalValueOf(TaxDomain domain, FormControllers fields) =>
    domain == TaxDomain.subdivision
    ? SubdivisionValue(name: fields.text('subdivision_name').trim())
    : PostalCountryValue(
        names: {
          for (final l in _postalNameLanguages) l: fields.text('name_$l').trim(),
        },
      );
