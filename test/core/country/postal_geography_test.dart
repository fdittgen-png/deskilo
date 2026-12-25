// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4536 -- what an address may name is reference data: every assigned ISO 3166-1 country, the operating countries
// among them, each named in the five languages with its source, and the subdivisions of the countries with a region
// list. A country outside the operating catalogue is named in the reader's language; a country with a list offers
// it, one without keeps a free-text region, and the store's rows replace the compile-time copy.
import 'dart:io';

import 'package:deskilo/core/country/country_catalog.dart';
import 'package:deskilo/core/country/postal_geography.dart';
import 'package:deskilo/core/country/postal_geography_seed.g.dart';
import 'package:deskilo/core/i18n/country_names.dart';
import 'package:deskilo/core/jurisdiction/installed_postal_layouts.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/tax_reference/seed.dart';

Map<String, Object?> _row(
  String domain,
  String country,
  String key,
  Map<String, Object?> value,
) => {
  'domain': domain,
  'country': country,
  'key': key,
  'valid_from': '1900-01-01',
  'valid_to': null,
  'value': value,
  'source': 'test',
  'confirmed': false,
};

void main() {
  tearDown(PostalGeography.reset);

  group('the reference rows', () {
    final rows = buildTaxReferenceSeed();
    final countries = [
      for (final r in rows)
        if (r.domain == 'postal_country') r,
    ];
    final subdivisions = [
      for (final r in rows)
        if (r.domain == 'subdivision') r,
    ];

    test('every assigned ISO 3166-1 country, once, upper-case alpha-2, named in five languages, with a source', () {
      expect(countries, hasLength(249));
      expect({for (final r in countries) r.country}, hasLength(249));
      for (final r in countries) {
        expect(r.country, matches(RegExp(r'^[A-Z]{2}$')));
        expect(r.key, 'name');
        final names = (r.value['names']! as Map).cast<String, String>();
        expect(names.keys.toSet(), {
          'de',
          'en',
          'es',
          'fr',
          'it',
        }, reason: r.country);
        expect(
          names.values.every((n) => n.trim().isNotEmpty && n != r.country),
          isTrue,
          reason: r.country,
        );
        expect(r.source, isNotEmpty);
      }
    });

    test('the operating countries are all postal countries', () {
      final postal = {for (final r in countries) r.country};
      expect(postal, containsAll(CountryCatalog.countries.map((c) => c.code)));
    });

    test('the subdivisions belong to postal countries: the seven lists, moved unchanged', () {
      final postal = {for (final r in countries) r.country};
      expect(subdivisions.every((r) => postal.contains(r.country)), isTrue);
      final count = <String, int>{};
      for (final r in subdivisions) {
        count[r.country] = (count[r.country] ?? 0) + 1;
      }
      expect(count, {
        'CA': 13,
        'CH': 26,
        'ES': 52,
        'IE': 26,
        'IT': 107,
        'RO': 42,
        'US': 59,
      });
    });

    test('the generated Dart copy is what the asset produces (no drift)', () {
      expect(
        File('lib/core/country/postal_geography_seed.g.dart')
            .readAsStringSync(),
        postalGeographySeedDart(rows),
        reason: 'dart run tool/build_tax_reference_seed.dart',
      );
    });
  });

  test('a country outside the operating catalogue is named in the reader\'s language; an unknown code stays a code', () {
    expect(CountryCatalog.isKnown('NZ'), isFalse);
    expect(
      localizedCountryName(AppLocalizationsFr(), 'NZ'),
      'Nouvelle-Zélande',
    );
    expect(localizedCountryName(AppLocalizationsDe(), 'NZ'), 'Neuseeland');
    expect(localizedCountryName(AppLocalizationsEn(), 'ZZ'), 'ZZ');
  });

  test(
    'a country with a list offers it, one without keeps a free-text region',
    () {
      final ro = postalLayoutOf('RO').region!;
      expect(ro.names, hasLength(42));
      expect(ro.names['B'], 'București');
      expect(
        postalLayoutOf('RO').regionText('B'),
        ro.printsName ? 'București' : 'B',
      );
      final nz = postalLayoutOf('NZ').region;
      expect(
        nz?.names ?? const {},
        isEmpty,
        reason: 'no list: any code is typed',
      );
    },
  );

  test(
    'the store\'s rows replace the compile-time copy; an empty read keeps it',
    () {
      final set = TaxReferenceSet.parse([
        _row('postal_country', 'NZ', 'name', {
          'names': {
            'de': 'Neuseeland',
            'en': 'New Zealand',
            'es': 'Nueva Zelanda',
            'fr': 'Nouvelle-Zélande',
            'it': 'Nuova Zelanda',
          },
        }),
        _row('subdivision', 'NZ', 'AUK', {'name': 'Auckland'}),
      ]);
      PostalGeography.install(
        countries: postalCountriesOfReference(set),
        regions: subdivisionsOfReference(set),
      );
      expect(PostalGeography.countries.map((c) => c.code), ['NZ']);
      expect(PostalGeography.namesIn('de_CH'), {'NZ': 'Neuseeland'}, reason: 'the language counts, not the region');
      expect(PostalGeography.namesIn('pl'), {'NZ': 'New Zealand'}, reason: 'a language without names reads English');
      expect(postalLayoutOf('NZ').region!.names, {'AUK': 'Auckland'});
      expect(
        PostalGeography.regionsOf('RO'),
        isEmpty,
        reason: 'the store answers for every country',
      );
      PostalGeography.reset();
      PostalGeography.install(countries: const [], regions: const {});
      expect(PostalGeography.countries, same(bundledPostalCountries));
    },
  );
}
