// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1303 S1 — a new workspace starts in the country the device is in.
//
// Onboarding hardcoded Germany (DE, EUR, Europe/Berlin) for everyone. The
// device's own region decides now when the catalog knows it; a language
// spoken as the main language of one catalog country decides next; and the
// operator's configured default country last (#5115: none when it is not a
// catalogue country). Nothing beyond the country is inferred.
import 'dart:ui';

import 'package:deskilo/core/locale/device_locale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the device region wins when the catalog knows it', () {
    final ch = initialCountryFor(const Locale('fr', 'CH'))!;
    expect(ch.code, 'CH');
    expect(ch.currencyCode, 'CHF');
    expect(initialCountryFor(const Locale('en', 'GB'))?.code, 'GB');
    expect(initialCountryFor(const Locale('de', 'AT'))?.code, 'AT');
  });

  test('a language alone picks its one country', () {
    expect(initialCountryFor(const Locale('it'))?.code, 'IT');
    expect(initialCountryFor(const Locale('de'))?.code, 'DE');
  });

  test('an unknown region falls back to the language, then to the configured default', () {
    expect(initialCountryFor(const Locale('es', 'MX'))?.code, 'ES');
    expect(initialCountryFor(const Locale('ja', 'JP'))?.code, 'FR', reason: 'the registry ships FR as the default');
    expect(initialCountryFor(null, fallbackCountry: 'DE')?.code, 'DE');
    expect(initialCountryFor(const Locale('ja', 'JP'), fallbackCountry: 'BE')?.code, 'BE',
        reason: 'an operator default other than FR');
  });

  // #5115 -- the defect: an invalid configured default read as France.
  test('no region, language or valid configured default: no suggestion', () {
    expect(initialCountryFor(const Locale('ja', 'JP'), fallbackCountry: 'ZZ'), isNull);
    expect(initialCountryFor(null, fallbackCountry: 'xx'), isNull);
  });

  test('currency and time zone come with the country', () {
    final fr = initialCountryFor(const Locale('fr', 'FR'))!;
    expect(fr.currencyCode, 'EUR');
    expect(fr.defaultTimezone, 'Europe/Paris');
  });
}
