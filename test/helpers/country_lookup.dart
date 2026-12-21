// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Driving the country lookup (CountryField) in a widget test: find the text
// the field shows, search it, read an option's label, pick an option.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The editable text inside the country lookup whose text field carries
/// [key].
Finder countryLookupText(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.byType(EditableText));

/// What the country lookup keyed [key] shows.
String countryLookupShown(WidgetTester tester, Key key) =>
    tester.widget<EditableText>(countryLookupText(key)).controller.text;

/// Opens the lookup keyed [key], types [query] and answers the label the
/// option [code] shows; fails when the lookup does not offer [code].
Future<String> searchCountryLookup(
  WidgetTester tester,
  Key key,
  String query,
  String code,
) async {
  final text = countryLookupText(key);
  await tester.ensureVisible(text);
  await tester.pumpAndSettle();
  await tester.tap(text);
  await tester.pump();
  await tester.enterText(text, query);
  await tester.pumpAndSettle();
  final option = find.byKey(ValueKey('master-data-option-$code'));
  expect(
    option,
    findsOneWidget,
    reason: 'the lookup offers $code for "$query"',
  );
  return tester
      .widget<Text>(
        find.descendant(of: option, matching: find.byType(Text)).first,
      )
      .data!;
}

/// Picks the option [code] of the open lookup.
Future<void> pickCountryOption(WidgetTester tester, String code) async {
  await tester.tap(find.byKey(ValueKey('master-data-option-$code')));
  await tester.pumpAndSettle();
}

/// Searches the lookup keyed [key] for [query] and picks [code]; answers
/// the label the option showed.
Future<String> pickInCountryLookup(
  WidgetTester tester,
  Key key,
  String query,
  String code,
) async {
  final label = await searchCountryLookup(tester, key, query, code);
  await pickCountryOption(tester, code);
  return label;
}
