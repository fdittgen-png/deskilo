// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 7 -- the week start and the format locale of Region & formats
// are short choices: at the desk a menu under their row (no sheet), the
// current one checked; on a phone the sheet. The choice lands in the profile.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/profile/presentation/widgets/regional_formats_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Future<FakeProfileRepository> _pumpScreen(WidgetTester tester, Size size) async {
  final profile = FakeProfileRepository();
  await pumpApp(
    tester,
    const RegionalFormatsScreen(),
    overrides: standardTestOverrides(pinFormats: false, profile: profile),
    size: size,
  );
  return profile;
}

Future<void> _open(WidgetTester tester, String row) async {
  final tile = find.byKey(ValueKey(row));
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

final _menuLines = find.byWidgetPredicate((w) => w is MenuItemButton);

void main() {
  testWidgets('at 1440 the week start opens as a menu under its row, the '
      'current one checked; the choice lands in the profile', (tester) async {
    final profile = await _pumpScreen(tester, const Size(1440, 900));
    await _open(tester, 'regional-week-start');

    expect(find.byType(BottomSheet), findsNothing);
    expect(_menuLines, findsNWidgets(WeekStartPref.values.length));
    final current = find.byKey(const ValueKey('regional-week-start-option-locale'));
    expect(find.descendant(of: current, matching: find.byIcon(Icons.check)), findsOneWidget);
    final row = tester.getRect(find.byKey(const ValueKey('regional-week-start')));
    expect(tester.getRect(current).top, greaterThanOrEqualTo(row.bottom - 1));

    await tester.tap(find.byKey(const ValueKey('regional-week-start-option-sunday')));
    await tester.pumpAndSettle();
    expect(_menuLines, findsNothing);
    expect(profile.formatPrefs.weekStart, WeekStartPref.sunday);
  });

  testWidgets('at 1440 the format locale opens as a menu too', (tester) async {
    final profile = await _pumpScreen(tester, const Size(1440, 900));
    await _open(tester, 'regional-locale');

    expect(find.byType(BottomSheet), findsNothing);
    expect(_menuLines, findsNWidgets(kFormatLocales.length + 1));
    final tag = kFormatLocales.first;
    await tester.tap(find.byKey(ValueKey('regional-locale-option-$tag')));
    await tester.pumpAndSettle();
    expect(profile.formatPrefs.formatLocale, tag);
  });

  testWidgets('at 390 the week start opens as the sheet, with the same lines', (
    tester,
  ) async {
    final profile = await _pumpScreen(tester, const Size(390, 844));
    await _open(tester, 'regional-week-start');

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(_menuLines, findsNothing);
    await tester.tap(find.byKey(const ValueKey('regional-week-start-option-monday')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(profile.formatPrefs.weekStart, WeekStartPref.monday);
  });
}
