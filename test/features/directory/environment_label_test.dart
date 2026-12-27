// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: two spaces of one pair share a name, so the picker marks
// the test one beside it; the real one stands without a mark.
import 'package:deskilo/features/directory/presentation/messenger/environment_pill.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('of two spaces with one name only the test one is marked', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              EnvironmentLabel('COWORKONTI', isProd: true),
              EnvironmentLabel('COWORKONTI', isProd: false),
            ],
          ),
        ),
      ),
    );
    expect(find.text('COWORKONTI'), findsNWidgets(2));
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('Real'), findsNothing);
    expect(find.byIcon(Icons.science_outlined), findsOneWidget);
    expect(find.byKey(const ValueKey('env-pill-dev')), findsOneWidget);
  });
}
