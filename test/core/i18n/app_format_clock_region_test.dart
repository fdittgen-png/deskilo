// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4818 -- one rule for the `auto` clock: on a business page it follows the business's country (a Paris business reads
// 24-hour times in English and in German), on a personal page the person's own format locale; an explicit 12- or
// 24-hour choice always wins. The time is written in the reader's language either way.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    for (final l in ['en', 'de', 'fr']) {
      await initializeDateFormatting(l);
    }
  });

  final nine = DateTime(2026, 5, 13, 9, 30);
  String at(
    String locale, {
    String? region,
    ClockPref clock = ClockPref.auto,
  }) => AppFormat(
    locale: locale,
    currencyCode: 'EUR',
    clock: clock,
    clockRegion: region,
  ).wallTime(nine);

  test('a French business reads 24-hour times in English and in German', () {
    expect(at('en_US', region: 'FR'), '09:30');
    expect(at('de_DE', region: 'FR'), '09:30');
  });

  test('a business in the United States reads 12-hour times, in the reader\'s language', () {
    expect(at('en_GB', region: 'US'), contains('9:30'));
    expect(at('en_GB', region: 'US').toLowerCase(), contains('am'));
  });

  test('a personal page follows the person\'s own format locale', () {
    expect(at('en_US').toLowerCase(), contains('am'));
    expect(at('de_DE'), '09:30');
  });

  test('an explicit choice wins over the country', () {
    expect(
      at('en_US', region: 'FR', clock: ClockPref.h12).toLowerCase(),
      contains('am'),
    );
    expect(at('en_US', region: 'US', clock: ClockPref.h24), '09:30');
  });

  test('a copy keeps the business\'s country', () {
    const business = AppFormat(
      locale: 'en_US',
      currencyCode: 'EUR',
      clockRegion: 'FR',
    );
    expect(business.copyWith(locale: 'en_US').wallTime(nine), '09:30');
  });
}
