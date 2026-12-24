// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page that names a house's prices also lists what is the house's own to
// set. A line stands there only when its page opens for the person: nobody is
// sent to a page that turns them away, or to a designer they cannot save in.
import 'package:deskilo/app/house/house_prices.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/organisation.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps the page of a house with nothing left to name, for a person who
/// holds [rights] in a business with [features].
Future<void> _pump(
  WidgetTester tester,
  Set<WorkspacePermission> rights, {
  Set<WorkspaceFeature>? features,
}) async {
  await tester.pumpWidget(ProviderScope(
    // A new person gets a new scope, not the values of the one before.
    key: UniqueKey(),
    overrides: [
      allServicesProvider.overrideWith((ref) async => const []),
      allPackagesProvider.overrideWith((ref) async => const []),
      vatRatesProvider.overrideWith((ref) async => const []),
      enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(rights),
      myMemberProvider.overrideWith((ref) async => null),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: HousePricesPage(
          workspace: Workspace(
            id: 'house', name: 'House', countryCode: 'FR', currencyCode: 'EUR',
            timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en',
          ),
          birth: HouseBirth(
            workspaceId: 'house', headWorkspaceId: 'head', plans: 0, services: 0, packages: 0,
            validationPolicies: 0, features: 0, amountsKept: true, coOwnersAdded: 0, pricesPending: true,
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// The addresses the page offers, of the four a house sets for itself.
Set<String> _offered() => {
  for (final route in const ['/billing', '/report-editor', '/documents', '/payment-methods'])
    if (find.byKey(ValueKey('house-own-$route')).evaluate().isNotEmpty) route,
};

void main() {
  testWidgets('the own layout is offered to who may save a design', (tester) async {
    await _pump(tester, {WorkspacePermission.designDocuments});
    expect(_offered(), {'/report-editor'});
    await _pump(tester, {WorkspacePermission.manageDocuments});
    expect(_offered(), {'/documents'}, reason: 'who keeps the links could not save a design');
    await _pump(tester, {WorkspacePermission.designDocuments, WorkspacePermission.manageDocuments});
    expect(_offered(), {'/report-editor', '/documents'});
  });

  testWidgets('every right offers every line, and a function that is off takes its line away', (tester) async {
    final all = WorkspacePermission.values.toSet();
    await _pump(tester, all);
    expect(_offered(), {'/billing', '/report-editor', '/documents', '/payment-methods'});
    await _pump(tester, all, features: {WorkspaceFeature.documents});
    expect(_offered(), {'/documents'});
  });

  testWidgets('with no line to offer the heading goes too', (tester) async {
    await _pump(tester, const {});
    expect(_offered(), isEmpty);
    expect(find.text(AppLocalizationsEn().houseOwnTitle), findsNothing);
  });
}
