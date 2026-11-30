// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4536 -- a supplier or a customer names any country an address may name, not only the countries a business can
// operate in: a supplier in New Zealand is saved, and its address prints the country in the reader's language; a code
// that names no country is still refused. The business's own sites keep the operating catalogue.
import 'package:deskilo/core/country/country_catalog.dart';
import 'package:deskilo/core/ui/country_field.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_save_step.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<String?> _save(String country) =>
    SupplierSaveStep(
      existing: const [],
      reference: ActiveTaxReference.current,
      onSave: (draft) async => 'new-id',
    ).submit(
      SupplierDraft(name: 'Kiwi Roasters', countryCode: country),
      lookupAppLocalizations(const Locale('en')),
      announce: (_) {},
    );

void main() {
  test('a supplier in a country outside the operating catalogue is saved; a code that names none is refused', () async {
    expect(
      CountryCatalog.isKnown('NZ'),
      isFalse,
      reason: 'the fixture must be outside the operating countries',
    );
    expect(await _save('NZ'), 'new-id');
    expect(await _save('nz'), 'new-id');
    expect(await _save('ZZ'), isNull);
  });

  test('the operating list stays the business\'s own; the postal list holds every operating country', () {
    expect(isKnownOrEmptyCountry('NZ'), isFalse);
    expect(isKnownOrEmptyCountry('NZ', list: CountryList.postal), isTrue);
    for (final c in CountryCatalog.countries) {
      expect(
        isKnownOrEmptyCountry(c.code, list: CountryList.postal),
        isTrue,
        reason: c.code,
      );
    }
  });

  test(
    'an address in New Zealand prints its country in the reader\'s language',
    () {
      const address = PersonalInfo(
        company: 'Kiwi Roasters',
        street: '12 Queen Street',
        postalCode: '1010',
        city: 'Auckland',
        countryCode: 'NZ',
      );
      for (final (AppLocalizations l10n, String name) in [
        (AppLocalizationsEn(), 'NEW ZEALAND'),
        (AppLocalizationsFr(), 'NOUVELLE-ZÉLANDE'),
        (AppLocalizationsDe(), 'NEUSEELAND'),
      ]) {
        final strings = reportStringsOf(l10n, formatLocale: null);
        final block = address.postalBlock(
          workspaceCountry: 'FR',
          countryName: strings.countryName,
        );
        expect(block.split('\n').last, name, reason: l10n.localeName);
      }
    },
  );
}
