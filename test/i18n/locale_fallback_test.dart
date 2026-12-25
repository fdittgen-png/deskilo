// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3483 -- a device in a language the app does not ship opens it in English,
// the canonical locale (ADR 0007), not in the alphabetically first one.
// `tool/build_l10n.dart` puts `en` first; Flutter's standard resolution falls back to
// the first supported locale, on all three MaterialApps at once.
import 'dart:io';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/shown_language.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The localizations a [device] reads the app in, through the delegates and
/// the resolution every MaterialApp of the app uses.
Future<AppLocalizations> _shownTo(WidgetTester tester, Locale device) async {
  tester.platformDispatcher.localesTestValue = [device];
  tester.platformDispatcher.localeTestValue = device;
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  late AppLocalizations l10n;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          l10n = AppLocalizations.of(context)!;
          return const SizedBox();
        },
      ),
    ),
  );
  return l10n;
}

void main() {
  const supported = AppLocalizations.supportedLocales;

  test('English leads the supported locales', () {
    expect(supported.first, const Locale('en'));
  });

  test('an unshipped language resolves to English, a shipped one to itself', () {
    Locale resolve(Locale device) =>
        basicLocaleListResolution([device], supported);
    for (final unshipped in ['nl', 'pl', 'pt', 'sv']) {
      expect(resolve(Locale(unshipped)), const Locale('en'), reason: unshipped);
    }
    expect(resolve(const Locale('fr', 'CA')).languageCode, 'fr');
    expect(resolve(const Locale('de', 'CH')).languageCode, 'de');
  });

  test('the fix is the list order, not a resolution callback', () {
    final hits = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('localeResolutionCallback'))
          f.path,
    ];
    expect(hits, isEmpty);
  });

  testWidgets('a Polish device sees English strings', (tester) async {
    final l10n = await _shownTo(tester, const Locale('pl'));
    expect(l10n.localeName, 'en');
  });

  // #5118 -- a shipped language in a region nobody listed: the language's
  // strings, and the nearest format of that language rather than English's.
  testWidgets('a Luxembourg French device reads French in a French format', (
    tester,
  ) async {
    const device = Locale('fr', 'LU');
    final l10n = await _shownTo(tester, device);
    expect(l10n.localeName, 'fr');
    final language = shownLanguage(chosen: null, device: [device]);
    expect(language, 'fr');
    final format = personalDefaultFormatLocale(
      language: language,
      deviceRegion: device.countryCode,
      operatorLocale: 'en_GB',
    );
    expect(format, 'fr_FR');
    expect(
      AppFormat(locale: format, currencyCode: 'EUR').number(1234.5),
      '1\u202f234,5',
    );
  });

  // #5118 -- the reading language and the regional format are independent:
  // English strings with Swiss German numbers, and the same English strings
  // with American ones.
  testWidgets('English strings keep their words in another regional format', (
    tester,
  ) async {
    final l10n = await _shownTo(tester, const Locale('en', 'CH'));
    expect(l10n.localeName, 'en');
    const swiss = AppFormat(locale: 'de_CH', currencyCode: 'CHF');
    const american = AppFormat(locale: 'en_US', currencyCode: 'USD');
    expect(swiss.number(1234.5), "1'234.5");
    expect(american.number(1234.5), '1,234.5');
    final english = await _shownTo(tester, const Locale('en', 'US'));
    expect(english.localeName, l10n.localeName);
  });
}
