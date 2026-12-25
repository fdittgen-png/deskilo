// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5115 -- the onboarding's country is a suggestion the person confirms: from
// the device, else from the operator's configured default. When neither names
// a catalogue country (an invalid configured default) no country is put in
// its place: none is chosen, and the suggested settings cannot be taken until
// the person picks one.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/settings/region_defaults.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/onboarding_flow.dart';

Future<void> _open(WidgetTester tester, {required String configured}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository(), deviceLocale: const Locale('ja', 'JP')), kindsOfServer,
        regionDefaultsProvider.overrideWithValue(RegionDefaults(country: configured)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('me-home-create')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
  await tester.pump();
}

bool _suggestedEnabled(WidgetTester tester) =>
    tester.widget<TextButton>(find.byKey(const ValueKey('onboarding-use-suggested'))).onPressed != null;

void main() {
  testWidgets('an operator default other than FR is the suggestion', (tester) async {
    await _open(tester, configured: 'BE');
    expect(_suggestedEnabled(tester), isTrue);
  });

  testWidgets('an invalid configured default suggests no country, and nothing is created on it', (tester) async {
    await _open(tester, configured: 'ZZ');
    expect(_suggestedEnabled(tester), isFalse, reason: 'the person picks the country first');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    const country = ValueKey('onboarding-workspace-country-label');
    expect(find.byKey(country), findsOneWidget);
    expect(countryLookupShown(tester, country), isEmpty);
  });
}
