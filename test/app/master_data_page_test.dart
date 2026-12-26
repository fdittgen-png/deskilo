// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4485 -- Settings > Master data as a person uses it, at a phone (390), a
// tablet (1024) and a desk (1440): every kind of master data is a card that
// opens its own screen; a member who may not open a kind's screen sees no card
// for it; the units are listed and open with the units feature off; a count
// that cannot be read shows the read failure, never a zero.
import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:deskilo/app/master_data/master_data_page.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/accounting_export_profile_providers.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart' show chargeCodesProvider;
import 'package:deskilo/features/money/providers/credit_providers.dart' show creditProductsProvider;
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart' show sessionProductsProvider;
import 'package:deskilo/features/sessions/providers/session_providers.dart' show sessionPractitionersProvider, sessionRoomsProvider, sessionTimetableProvider;
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _sizes = [Size(390, 844), Size(1024, 768), Size(1440, 900)];

const _ws = 'ws-1';

/// The page at [Routes.settingsMasterData], each kind's screen a stand-in
/// that names its address.
GoRouter _router() => GoRouter(
  initialLocation: Routes.settingsMasterData,
  routes: [
    GoRoute(
      path: Routes.settingsMasterData,
      builder: (_, _) => const MasterDataPage(),
    ),
    // #4653 -- one route per page: day packages, carnets and fee bands share the pricing page
    for (final route in {for (final k in MasterDataKind.values) k.route})
      GoRoute(
        path: route,
        builder: (_, _) => Scaffold(body: Text('opened $route')),
      ),
  ],
);

List<Override> _reads({Exception? unitsFail}) => [
  workspaceUnitListProvider(_ws).overrideWith(
    (ref) async => unitsFail == null ? builtInUnits : throw unitsFail,
  ),
  vatRatesProvider.overrideWith((ref) async => const []),
  stockItemsProvider(_ws).overrideWith((ref) async => const []),
  itemGroupListProvider(_ws).overrideWith((ref) async => const []),
  allServicesProvider.overrideWith((ref) async => const []),
  stockPlaceConfigsProvider(_ws).overrideWith((ref) async => const []),
  tillDrawerProvider(_ws).overrideWith((ref) async => const []),
  suppliersProvider(_ws).overrideWith((ref) async => const []),
  billingCustomersProvider(_ws).overrideWith((ref) async => const []),
  sitesProvider.overrideWith((ref) async => const []),
  chargeCodesProvider(_ws).overrideWith((ref) async => const []),
  connectedTillBoardsProvider(_ws).overrideWith((ref) async => const []),
  cashReasonsProvider(_ws).overrideWith((ref) async => const []),
  serviceCategoriesProvider(_ws).overrideWith((ref) async => const []),
  tillCategoriesProvider(_ws).overrideWith((ref) async => const []), // #4530
  accountingExportProfilesProvider(_ws).overrideWith((ref) async => const []),
  sessionRoomsProvider(_ws).overrideWith((ref) async => const []), // #3630
  sessionPractitionersProvider(_ws).overrideWith((ref) async => const []), // #3630
  sessionTimetableProvider(_ws).overrideWith((ref) async => const []), // #3631
  sessionProductsProvider(_ws).overrideWith((ref) async => const []), // #3633
  allPackagesProvider.overrideWith((ref) async => const []), // #4653
  creditProductsProvider.overrideWith((ref) async => const []),
  feeBandsProvider.overrideWith((ref) async => const []),
  spaceRentalLinesProvider(_ws).overrideWith((ref) async => const []), // #4690, #4720
  numberSequencesProvider.overrideWith((ref) async => const []), // #4996
];

Future<GoRouter> _open(
  WidgetTester tester,
  Size size, {
  Set<WorkspaceFeature>? features,
  Set<WorkspacePermission>? held,
  Exception? unitsFail,
}) async {
  final router = _router();
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(
        features ?? WorkspaceFeature.values.toSet(),
      ),
      myPermissionsProvider.overrideWithValue(
        held ?? WorkspacePermission.values.toSet(),
      ),
      ..._reads(unitsFail: unitsFail),
    ],
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _card(MasterDataKind k) =>
    find.byKey(ValueKey('master-data-card-${k.name}'));

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const ValueKey('master-data-list')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// The permissions that show the card of [kind]: its route's; for the rental prices only those that price, since that
/// page also opens to who keeps the lease or the rented floors.
Set<WorkspacePermission> _asked(MasterDataKind kind) => kind == MasterDataKind.spaceRentalFees
    ? const {WorkspacePermission.manageBilling, WorkspacePermission.manageServices}
    : routePermissions[kind.route]!;

void main() {
  for (final size in _sizes) {
    final w = size.width.toInt();

    testWidgets('at $w every card opens its own screen', (tester) async {
      final router = await _open(tester, size);
      for (final k in MasterDataKind.values) {
        await _reveal(tester, _card(k));
        expect(find.text(k.title(_en)), findsWidgets, reason: k.name);
        await tester.tap(_card(k));
        await tester.pumpAndSettle();
        expect(find.text('opened ${k.route}'), findsOneWidget, reason: k.name);
        router.go(Routes.settingsMasterData);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('at $w a member who may not open a kind sees no card for it', (
      tester,
    ) async {
      for (final k in MasterDataKind.values) {
        final held = WorkspacePermission.values.toSet().difference(
          routePermissions[k.route]!,
        );
        await _open(tester, size, held: held);
        expect(_card(k), findsNothing, reason: k.name);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      // a kind whose feature is off has no card either
      await _open(
        tester,
        size,
        features: WorkspaceFeature.values.toSet()
          ..remove(WorkspaceFeature.vatManagement),
      );
      expect(_card(MasterDataKind.vatRates), findsNothing);
    });

    testWidgets('at $w the suppliers have a card while one of their two functions is on', (tester) async {
      const both = [WorkspaceFeature.supplyExpenses, WorkspaceFeature.purchases];
      for (final (off, shown) in [([both.first], true), ([both.last], true), (both, false)]) {
        await _open(tester, size, features: WorkspaceFeature.values.toSet()..removeAll(off));
        if (shown) await _reveal(tester, _card(MasterDataKind.suppliers));
        expect(_card(MasterDataKind.suppliers), shown ? findsOneWidget : findsNothing, reason: '$off');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets(
      'at $w the units are listed and open with the units feature off',
      (tester) async {
        await _open(
          tester,
          size,
          features: WorkspaceFeature.values.toSet()
            ..remove(WorkspaceFeature.unitsOfMeasure),
        );
        expect(_card(MasterDataKind.units), findsOneWidget);
        expect(
          find.text(_en.masterDataCount(builtInUnits.length)),
          findsOneWidget,
        );
        await tester.tap(_card(MasterDataKind.units));
        await tester.pumpAndSettle();
        expect(find.text('opened ${Routes.settingsUnits}'), findsOneWidget);
      },
    );

    testWidgets(
      'at $w a count that cannot be read shows the read failure, never zero',
      (tester) async {
        await _open(tester, size, unitsFail: Exception('down'));
        // the units' failure, with its own Try again; no count, not a zero
        expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('master-data-retry-units')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('master-data-count-units')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: _card(MasterDataKind.units),
            matching: find.text(_en.masterDataCount(0)),
          ),
          findsNothing,
        );
        // the card still opens its screen
        expect(_card(MasterDataKind.units), findsOneWidget);
        // the other kinds still count
        expect(
          find.byKey(const ValueKey('master-data-count-vatRates')),
          findsOneWidget,
        );
      },
    );
  }

  // #4996 -- the number sequences are on the page, under Organisation
  testWidgets('the number sequences card opens their screen, and is absent with the feature off', (tester) async {
    await _open(tester, _sizes.first);
    final card = _card(MasterDataKind.numberSequences);
    await _reveal(tester, card);
    expect(find.descendant(of: card, matching: find.text(_en.numberSequencesTitle)), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text(_en.masterDataNumberSequencesDesc)), findsOneWidget);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('opened ${Routes.settingsNumberSequences}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, _sizes.first, features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.numberSequences));
    expect(card, findsNothing);
  });

  testWidgets('the search narrows the cards by name', (tester) async {
    await _open(tester, _sizes.first);
    await tester.enterText(
      find.byKey(const ValueKey('master-data-search')),
      _en.bookRoleSuppliers.toLowerCase(),
    );
    await tester.pumpAndSettle();
    expect(_card(MasterDataKind.suppliers), findsOneWidget);
    expect(_card(MasterDataKind.units), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('master-data-search')),
      'zzz',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('master-data-no-match')), findsOneWidget);
  });

  testWidgets('the search finds the delivery charges by the words a person says for them', (tester) async {
    await _open(tester, _sizes.first);
    await tester.enterText(find.byKey(const ValueKey('master-data-search')), 'Postage');
    await tester.pumpAndSettle();
    expect(_card(MasterDataKind.deliveryCharges), findsOneWidget);
    expect(_card(MasterDataKind.units), findsNothing);
  });

  testWidgets('one column on a phone, three at the desk', (tester) async {
    await _open(tester, _sizes.first);
    final phone = [
      for (final k in [MasterDataKind.items, MasterDataKind.itemGroups])
        tester.getRect(_card(k)),
    ];
    expect(phone[1].top, greaterThan(phone[0].top));
    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, _sizes.last);
    final desk = [
      for (final k in [
        MasterDataKind.items,
        MasterDataKind.itemGroups,
        MasterDataKind.services,
      ])
        tester.getRect(_card(k)),
    ];
    expect(desk.map((r) => r.top).toSet(), hasLength(1));
  });

  test('the page opens to whom one of its kinds opens: its route asks the union of theirs', () {
    expect(routePermissions[Routes.settingsMasterData], {
      for (final k in MasterDataKind.values) ..._asked(k),
    });
  });

  test('the card of the rental prices is for those who price, not for who only keeps the lease', () {
    expect(MasterDataKind.spaceRentalFees.opensFor((_) => true, {WorkspacePermission.manageBilling}), isTrue);
    expect(MasterDataKind.spaceRentalFees.opensFor((_) => true, {WorkspacePermission.manageLease}), isFalse);
  });
}
