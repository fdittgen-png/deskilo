// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card of a house asks for the tax rates before the prices. It asks no more once somebody said that the house is
// not registered for VAT; a house nobody asked yet is stored the same way, without a date, and is still asked.
import 'package:deskilo/app/house/house_prices.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/organisation.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/organisation_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps the card of a house in France without a rate: with the stored place in VAT [regime], confirmed at [confirmed].
Future<void> _pump(WidgetTester tester, {required String regime, DateTime? confirmed}) async {
  final house = Workspace(
    id: 'house',
    name: 'House',
    countryCode: 'FR',
    currencyCode: 'EUR',
    timezone: 'Europe/Paris',
    inviteCode: '',
    defaultLocale: 'en',
    vatRegime: regime,
    vatRegimeConfirmedAt: confirmed,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        houseBirthProvider.overrideWith(
          (ref, id) async => const HouseBirth(
            workspaceId: 'house',
            headWorkspaceId: 'head',
            plans: 0,
            services: 1,
            packages: 0,
            validationPolicies: 0,
            features: 0,
            amountsKept: true,
            coOwnersAdded: 0,
            pricesPending: true,
          ),
        ),
        allServicesProvider.overrideWith(
          (ref) async => const [
            ServiceItem(id: 'coffee', workspaceId: 'house', name: 'Coffee', priceCents: 0, active: false),
          ],
        ),
        allPackagesProvider.overrideWith((ref) async => const []),
        vatRatesProvider.overrideWith((ref) async => const []),
        currentWorkspaceProvider.overrideWith((ref) async => house),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: HousePricesCard(workspace: house)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The line that asks for the rates.
final Finder _asks = find.byKey(const ValueKey('house-prices-rates'));

/// Whether the prices can be named already.
bool _pricesOpen(WidgetTester tester) =>
    tester.widget<ListTile>(find.byKey(const ValueKey('house-prices-name'))).enabled;

void main() {
  testWidgets('a house registered for VAT is asked for its rates before its prices', (tester) async {
    await _pump(tester, regime: 'vat_registered', confirmed: DateTime.utc(2026));
    expect(_asks, findsOneWidget);
    expect(_pricesOpen(tester), isFalse);
  });

  testWidgets('a house that said it is not registered is asked for no rate and names its prices', (tester) async {
    await _pump(tester, regime: 'not_subject', confirmed: DateTime.utc(2026));
    expect(_asks, findsNothing);
    expect(find.text(AppLocalizationsEn().houseNotRegistered), findsOneWidget);
    expect(_pricesOpen(tester), isTrue);
  });

  testWidgets('a house nobody asked yet is still asked for its rates', (tester) async {
    await _pump(tester, regime: 'not_subject');
    expect(_asks, findsOneWidget);
    expect(_pricesOpen(tester), isFalse);
  });
}
