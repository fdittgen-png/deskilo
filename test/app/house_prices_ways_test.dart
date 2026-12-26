// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page that names a house's prices also lists what is the house's own to
// set. A line stands there only when its page opens for the person: nobody is
// sent to a page that turns them away, or to a designer they cannot save in.
import 'package:deskilo/app/house/house_prices.dart';
import 'package:deskilo/core/failure/moved_value.dart';
import 'package:deskilo/core/ui/master_data_field.dart';
import 'package:deskilo/features/money/domain/commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/package.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/organisation.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The house's catalogue: one service and one package to name, each with the rate stored on it. A change is kept as the
/// server keeps it: what is not sent stays, an empty rate clears the stored one.
class _Catalogue implements CommercialTermsRepository {
  ServiceItem service = const ServiceItem(id: 'coffee', workspaceId: 'house', name: 'Coffee', priceCents: 0, active: false, vatRateId: 'r-red');
  Package package = const Package(id: 'ten', workspaceId: 'house', name: 'Ten days', days: 10, priceCents: 0, active: false, vatRateId: 'r-std');

  /// Whether the next read of the services misses the one there is.
  bool missesOnce = false;

  /// Whether somebody else changed the service since the page showed it.
  bool changedMeanwhile = false;

  /// The services as a read answers them.
  List<ServiceItem> read() {
    final missed = missesOnce;
    missesOnce = false;
    return [if (!missed) service];
  }

  @override
  Future<ServiceItem> updateService(ServiceItem seen, ServiceChange change) async {
    if (changedMeanwhile) throw ServiceChangedMeanwhile([MovedValue(column: 'price_cents', seen: seen.priceCents, now: 250)]);
    return service = service.copyWith(
      priceCents: change.priceCents ?? service.priceCents, active: change.active ?? service.active, vatRateId: change.vatRateId ?? service.vatRateId);
  }

  @override
  Future<Package> updatePackage(String packageId, {String? name, int? days, int? priceCents, bool? active, String? vatRateId}) async => package = package.copyWith(
    priceCents: priceCents ?? package.priceCents, active: active ?? package.active, vatRateId: vatRateId ?? package.vatRateId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pumps the page of a house for a person who holds [rights] in a business with [features]: with what [catalogue] has
/// to name (without one: nothing), [registered] for VAT or not, and whether somebody was [asked] about it.
Future<void> _pump(
  WidgetTester tester,
  Set<WorkspacePermission> rights, {
  Set<WorkspaceFeature>? features,
  _Catalogue? catalogue,
  bool registered = true,
  bool asked = true,
}) async {
  final house = Workspace(
    id: 'house', name: 'House', countryCode: 'FR', currencyCode: 'EUR',
    timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', vatRegime: registered ? 'vat_registered' : 'not_subject',
    vatRegimeConfirmedAt: asked ? DateTime.utc(2026) : null,
  );
  await tester.pumpWidget(ProviderScope(
    // A new person gets a new scope, not the values of the one before.
    key: UniqueKey(),
    overrides: [
      allServicesProvider.overrideWith((ref) async => catalogue?.read() ?? const []),
      allPackagesProvider.overrideWith((ref) async => [?catalogue?.package]),
      vatRatesProvider.overrideWith((ref) async => [
        if (catalogue != null) ...const [VatRate(id: 'r-std', label: '20 %', percent: 20), VatRate(id: 'r-red', label: '5.5 %', percent: 5.5)],
      ]),
      if (catalogue != null) commercialTermsProvider.overrideWithValue(catalogue),
      currentWorkspaceProvider.overrideWith((ref) async => house),
      enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(rights),
      myMemberProvider.overrideWith((ref) async => null),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: HousePricesPage(
          workspace: house,
          birth: const HouseBirth(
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

  testWidgets('a house not registered for VAT names a price without a rate, and the stored rate comes back when it registers', (tester) async {
    final catalogue = _Catalogue();
    Finder rate(String id) => find.byWidgetPredicate((w) => w is MasterDataField && w.fieldKey == 'rate-$id');
    String shown(String id) => tester.widget<MasterDataField>(rate(id)).controller.text;
    await _pump(tester, const {}, catalogue: catalogue);
    expect([shown('coffee'), shown('ten')], ['r-red', 'r-std']);

    await _pump(tester, const {}, catalogue: catalogue, registered: false);
    expect(rate('coffee'), findsNothing);
    expect(rate('ten'), findsNothing);
    for (final id in ['coffee', 'ten']) {
      await tester.enterText(find.descendant(of: find.byKey(ValueKey('house-price-$id')), matching: find.byType(EditableText)), '3');
      final activate = find.byKey(ValueKey('house-activate-$id'));
      await tester.ensureVisible(activate);
      await tester.tap(activate);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('house-row-$id')), findsNothing, reason: 'the price is named: no rate is asked for');
    }
    expect((catalogue.service.priceCents, catalogue.service.vatRateId), (300, 'r-red'));
    expect((catalogue.package.priceCents, catalogue.package.vatRateId), (300, 'r-std'));

    catalogue
      ..service = catalogue.service.copyWith(active: false)
      ..package = catalogue.package.copyWith(active: false);
    await _pump(tester, const {}, catalogue: catalogue);
    expect([shown('coffee'), shown('ten')], ['r-red', 'r-std']);
  });

  testWidgets('a house nobody asked about VAT yet is offered the rates its card asked for', (tester) async {
    await _pump(tester, const {}, catalogue: _Catalogue(), registered: false, asked: false);
    for (final id in ['coffee', 'ten']) {
      expect(find.byWidgetPredicate((w) => w is MasterDataField && w.fieldKey == 'rate-$id'), findsOneWidget, reason: id);
    }
  });

  /// Types 3 as the price of the coffee and brings its "Activate" into view, which is answered.
  Future<Finder> typed(WidgetTester tester) async {
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('house-price-coffee')), matching: find.byType(EditableText)), '3');
    final activate = find.byKey(const ValueKey('house-activate-coffee'));
    await tester.ensureVisible(activate);
    await tester.pumpAndSettle();
    return activate;
  }

  testWidgets('a service that is not in the list any more when its price is saved: its row says that it was not saved', (tester) async {
    final catalogue = _Catalogue();
    await _pump(tester, const {}, catalogue: catalogue);
    final activate = await typed(tester);
    // the list was read again behind the page, which was not drawn since
    catalogue.missesOnce = true;
    final container = ProviderScope.containerOf(tester.element(activate))..invalidate(allServicesProvider);
    expect(await container.read(allServicesProvider.future), isEmpty);
    await tester.tap(activate);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const ValueKey('house-row-coffee')), matching: find.text(AppLocalizationsEn().servicesSaveFailed)), findsOneWidget);
    expect(catalogue.service.priceCents, 0);
    await tester.tap(await typed(tester));
    await tester.pumpAndSettle();
    expect((catalogue.service.priceCents, catalogue.service.active), (300, true), reason: 'the list was read again');
  });

  testWidgets('a service somebody else changed meanwhile: its row says so and nothing is stored', (tester) async {
    final catalogue = _Catalogue()..changedMeanwhile = true;
    await _pump(tester, const {}, catalogue: catalogue);
    await tester.tap(await typed(tester));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const ValueKey('house-row-coffee')), matching: find.text(AppLocalizationsEn().refusalChangedMeanwhile)), findsOneWidget);
    expect((catalogue.service.priceCents, catalogue.service.active), (0, false));
  });

  testWidgets('with no line to offer the heading goes too', (tester) async {
    await _pump(tester, const {});
    expect(_offered(), isEmpty);
    expect(find.text(AppLocalizationsEn().houseOwnTitle), findsNothing);
  });
}
