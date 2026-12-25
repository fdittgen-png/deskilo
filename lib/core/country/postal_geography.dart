// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4536 -- what an address may name: any country of ISO 3166-1, with its name in each language the app speaks, and the
// subdivisions (ISO 3166-2) of the countries that have a list. Reference data of the tax reference store (the
// `postal_country` and `subdivision` rows), wider than [CountryCatalog], the countries a workspace can be created in:
// a customer or a supplier abroad names any of these. The installed rows once the app has read the store, else the
// compile-time copy of the seed.
//
// The compile-time copy is a deferred library: on the web it is a chunk of its own, never in the first load. The app installs
// the rows of the bundled tax reference at start-up (installBundledTaxReference) before anything renders, so the copy is
// fetched only when something asks for it before then (ensureLoaded); until then an address names no country beyond them.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'postal_geography_seed.g.dart' deferred as seed;

/// The language a name falls back to.
const _fallbackLanguage = 'en';

/// A country an address may name, with its name by language code.
class PostalCountry {
  const PostalCountry(this.code, this.names);

  final String code;
  final Map<String, String> names;

  /// Its name in [language] (`fr`, `fr_CH`), else in English, else its code.
  String nameIn(String language) =>
      names[language.split(RegExp('[-_]')).first] ?? names[_fallbackLanguage] ?? code;
}

/// The countries and subdivisions an address may name.
abstract final class PostalGeography {
  static List<PostalCountry>? _countries;
  static Map<String, Map<String, String>>? _regions;
  static bool _seedLoaded = false;
  static Future<void>? _seedLoading;

  /// Fetches the compile-time copy (once; a failed fetch is asked for again). A flag, not the finished future, answers
  /// whether it is there: a future keeps the zone it completed in.
  static Future<void> ensureLoaded() async {
    if (_seedLoaded) return;
    try {
      await (_seedLoading ??= seed.loadLibrary());
      _seedLoaded = true;
    } on Object {
      _seedLoading = null;
      rethrow;
    }
  }

  /// Every country an address may name, by code.
  static List<PostalCountry> get countries =>
      _countries ?? (_seedLoaded ? seed.bundledPostalCountries : const []);

  /// The country of [code], or null when no address may name it.
  static PostalCountry? countryOf(String code) {
    for (final c in countries) {
      if (c.code == code) return c;
    }
    return null;
  }

  /// [code]'s name in [language], or null when no address may name it.
  static String? nameOf(String code, String language) =>
      countryOf(code)?.nameIn(language);

  /// The name in [language] of every country an address may name, by code: what a file writes a country as, and what it is
  /// read back by. A person chooses a country in the shared field, never from this map.
  static Map<String, String> namesIn(String language) => {
    for (final country in countries) country.code: country.nameIn(language),
  };

  /// The subdivisions of [country]'s addresses, by code (after the country) with the name its post prints; empty
  /// when the country has no list.
  static Map<String, String> regionsOf(String country) =>
      (_regions ?? (_seedLoaded ? seed.bundledSubdivisions : const <String, Map<String, String>>{}))[country] ?? const {};

  /// Installs the rows read from the store; an empty read keeps what was there.
  static void install({
    required List<PostalCountry> countries,
    required Map<String, Map<String, String>> regions,
  }) {
    if (countries.isNotEmpty) _countries = List.unmodifiable(countries);
    if (regions.isNotEmpty) _regions = Map.unmodifiable(regions);
  }

  /// Back to the compile-time copy, once loaded (tests).
  static void reset() {
    _countries = null;
    _regions = null;
  }
}

/// The `postal_country` rows in force of [set], by code.
List<PostalCountry> postalCountriesOfReference(TaxReferenceSet set) => [
  for (final row in set.resolved(null).where(TaxDomain.postalCountry))
    if (row.value case final PostalCountryValue v)
      if (v.names.isNotEmpty) PostalCountry(row.country, v.names),
]..sort((a, b) => a.code.compareTo(b.code));

/// The `subdivision` rows in force of [set], by country then code.
Map<String, Map<String, String>> subdivisionsOfReference(TaxReferenceSet set) {
  final out = <String, Map<String, String>>{};
  for (final row in set.resolved(null).where(TaxDomain.subdivision)) {
    if (row.value case final SubdivisionValue v) {
      (out[row.country] ??= {})[row.key] = v.name;
    }
  }
  return out;
}
