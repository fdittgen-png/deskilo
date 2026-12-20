// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Text-expansion survival: the main surfaces render in every launch
// locale at phone width without a RenderFlex overflow.
//
// Sparkilo ships a generated pseudo-locale for this. DesKilo does not
// need one — deliberately: HARD RULE #1 lands all five translations in
// the same PR, so there is no pre-translation window for a pseudo-locale
// to cover. What remains worth catching is the layout that only breaks
// in a language the developer does not read — German compounds and
// French phrases run 20–40% past the English a screen was eyeballed in.
// So this walks the real locales instead of a synthetic one: honest
// strings, real failure.
//
// Navigation is BY ICON, never by label — the labels are the very thing
// under test, and they change per locale.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_floor_plan_repository.dart';
import '../helpers/mock_providers.dart';
import '../helpers/navigation.dart';

/// One representative phone: 360 logical px is a Pixel-class width and
/// the narrowest mainstream device. Portrait, so the landscape split
/// (which triggers whenever W > H) stays out of the way.
const _phone = Size(360, 740);

/// Every shipped language but the canonical English, read from the bundles
/// so a new language is walked without editing this file.
final _launchLocales = [
  for (final locale in AppLocalizations.supportedLocales)
    if (locale.languageCode != 'en') locale,
];

Future<void> _pumpApp(WidgetTester tester, Locale locale) async {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.localesTestValue = [locale];
  tester.platformDispatcher.localeTestValue = locale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);

  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Fails with the locale and surface named — an overflow deep in a
/// pumpAndSettle is unfindable without the attribution.
void _expectNoOverflow(WidgetTester tester, Locale locale, String surface) {
  final e = tester.takeException();
  expect(
    e,
    isNull,
    reason: '"$surface" under ${locale.languageCode} at '
        '${_phone.width.toInt()}px threw: $e — almost always a RenderFlex '
        'overflow from a string longer than the English this layout was '
        'built against. Wrap with Expanded/Flexible, ellipsize, or let it '
        'wrap.',
  );
}

void main() {
  testWidgets(
      'the German walk survives a 1.3× text scale — large-font users '
      'expand every string at once, like a longer language does (#402)',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const locale = Locale('de');
    await _pumpApp(tester, locale);
    _expectNoOverflow(tester, locale, 'boot → Reserve hub @1.3×');
    await tapNavIcon(tester, Icons.calendar_month_outlined);
    _expectNoOverflow(tester, locale, 'Calendar @1.3×');
    await tapAppBarIcon(tester, Icons.inbox_outlined);
    _expectNoOverflow(tester, locale, 'Alerts @1.3×');
    await tapNavIcon(tester, Icons.account_balance_wallet_outlined);
    _expectNoOverflow(tester, locale, 'Money @1.3×');
    await tapAppBarIcon(tester, Icons.settings_outlined);
    _expectNoOverflow(tester, locale, 'Settings @1.3×');
  });

  for (final locale in _launchLocales) {
    testWidgets('main surfaces survive ${locale.languageCode} at phone width',
        (tester) async {
      await _pumpApp(tester, locale);
      _expectNoOverflow(tester, locale, 'boot → Reserve hub');

      // Growth guard: this walk hardcodes the destinations, so a NEW
      // shell destination must fail here (and get added below) instead
      // of silently shipping with zero expansion coverage.
      expect(
        find.descendant(
          of: find.byType(ShellBottomBar),
          matching: find.byType(InkWell),
        ),
        findsNWidgets(4),
        reason: 'The shell bar gained or lost a destination — update the '
            'walk in this test so every surface keeps expansion coverage.',
      );

      await tapNavIcon(tester, Icons.calendar_month_outlined);
      _expectNoOverflow(tester, locale, 'Calendar');

      await openMembersTab(tester);
      _expectNoOverflow(tester, locale, 'Members');

      await tapNavIcon(tester, Icons.account_balance_wallet_outlined);
      _expectNoOverflow(tester, locale, 'Money (bill)');

      // The bell is a shortcut onto the calendar's Alerts view (the
      // calendar holds the alerts): no pushed route, nothing to come back
      // FROM.
      await tapAppBarIcon(tester, Icons.inbox_outlined);
      _expectNoOverflow(tester, locale, 'Events');

      await tapAppBarIcon(tester, Icons.settings_outlined);
      _expectNoOverflow(tester, locale, 'Settings');
    });
  }
}
