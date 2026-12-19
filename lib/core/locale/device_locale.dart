// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../country/country_catalog.dart';
import '../settings/region_defaults.dart';
import '../settings/setting_defaults.g.dart';

part 'device_locale.g.dart';

/// #1303 S1 — the locale the DEVICE reports, not the app's language
/// override: where the person creating a workspace most likely is.
///
/// A provider so a test can set it; the app reads the platform.
@Riverpod(keepAlive: true)
Locale deviceLocale(Ref ref) => PlatformDispatcher.instance.locale;

/// The country a new workspace starts from, derived from [device].
///
/// The device's own region when the catalog knows it (`fr_CH` → CH); else
/// a language spoken as the main language of exactly one catalog country
/// (`de` → DE, `it` → IT); else the registry's default country
/// (`locale.default_country`, as the operator configures it). Never inferred
/// further: currency and time zone follow the country and stay editable,
/// and nothing legal or fiscal is derived from a locale.
///
/// #5115 -- a suggestion only, the person confirms or changes it: null when
/// none of the three names a catalogue country (an invalid configured
/// default), and the person picks one. No country is ever put in its place.
Country? initialCountryFor(
  Locale? device, {
  String fallbackCountry = SettingDefaults.localeDefaultCountry,
}) {
  final region = device?.countryCode;
  if (CountryCatalog.lookup(region) case final country?) return country;
  final byLanguage = switch (device?.languageCode) {
    'fr' => 'FR',
    'de' => 'DE',
    'es' => 'ES',
    'it' => 'IT',
    'nl' => 'NL',
    'pt' => 'PT',
    'pl' => 'PL',
    _ => null,
  };
  return CountryCatalog.lookup(byLanguage) ?? CountryCatalog.lookup(fallbackCountry);
}

/// [initialCountryFor] for this device, falling back to the platform's
/// default country (`locale.default_country`).
final initialCountryProvider = Provider<Country?>(
  (ref) => initialCountryFor(
    ref.watch(deviceLocaleProvider),
    fallbackCountry: ref.watch(regionDefaultsProvider).country,
  ),
);
