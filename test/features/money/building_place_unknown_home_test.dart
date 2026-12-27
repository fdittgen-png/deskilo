// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While another business opens, its country is not known yet: the place of a building then shows no country of its own,
// says nothing to the form, and a building abroad keeps its country and the word about the VAT.
import 'package:deskilo/features/money/presentation/widgets/building_place_fields.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _country = ValueKey('place-country');
const _owes = ValueKey('place-owes');

/// Shows the place of a building in [country] for a business in [home]; everything the field tells goes into [told].
Future<void> _pump(WidgetTester tester, {required String home, String? country, required List<String?> told}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BuildingPlaceFields(
            keyPrefix: 'place',
            home: home,
            country: country,
            customerOwes: country != null,
            onChanged: (country, {required owes}) => told.add(country),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The text the country field holds.
String _text(WidgetTester tester) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(_country), matching: find.byType(EditableText), matchRoot: true),
    )
    .controller
    .text;

void main() {
  testWidgets('a building at home shows no country while the business is not known, and writes none', (tester) async {
    final told = <String?>[];
    await _pump(tester, home: 'FR', told: told);
    final known = _text(tester);
    expect(known, isNotEmpty);

    await _pump(tester, home: '', told: told);
    expect(_text(tester), isEmpty);

    await _pump(tester, home: 'FR', told: told);
    expect(_text(tester), known);
    expect(told, isEmpty);
  });

  testWidgets('a building abroad keeps its country and the word about the VAT meanwhile', (tester) async {
    final told = <String?>[];
    await _pump(tester, home: 'FR', country: 'DE', told: told);
    final abroad = _text(tester);

    for (final home in ['', 'FR']) {
      await _pump(tester, home: home, country: 'DE', told: told);
      expect(_text(tester), abroad);
      expect(tester.widget<SwitchListTile>(find.byKey(_owes)).value, isTrue);
    }
    expect(told, isEmpty);
  });
}
