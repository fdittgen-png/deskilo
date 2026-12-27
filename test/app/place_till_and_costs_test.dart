// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of the page of a place the Demo has nothing for: the tills and the costs. What each says, for whom, and where it
// leads; and what a rental and a lease say of a place they cover or not.
import 'package:deskilo/app/place_page/costs_here.dart';
import 'package:deskilo/app/place_page/till_here.dart';
import 'package:deskilo/core/navigation/place_seams.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/core/ui/place_use_line.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_fields.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/reservations/presentation/widgets/rent_out_place_field.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/cost_allocation_rule_form.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/place_page_host.dart';
import '../helpers/pump_app.dart';

const _site = PlanPlace(kind: PlaceKind.site, id: 's', name: 'Harbour', path: 'Harbour');
const _room = PlanPlace(kind: PlaceKind.office, id: 'o', name: 'Hall', path: 'Harbour › Hall', parent: (kind: 'site', id: 's'));
const _workspace = Workspace(
  id: 'w',
  name: 'Business',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// A rule that spreads the energy over [places] from [from] until [to].
AllocationRule _rule(List<PlaceRef> places, {DateTime? from, DateTime? to, bool retired = false, String category = 'energy'}) =>
    AllocationRule(
      ruleId: '$category${places.length}',
      revision: 1,
      category: category,
      purchaseLineId: null,
      effectiveFrom: from ?? DateTime(2026),
      effectiveTo: to,
      basis: 'area',
      weights: [for (final p in places) AllocationWeight(resourceKind: p.kind, resourceId: p.id, weight: 1)],
      retired: retired,
    );

/// The line [kind] of [place] in a business with these [tills] and [rules].
Future<void> _pump(
  WidgetTester tester,
  PlaceUseKind kind,
  PlaceRef place, {
  List<DrawerTill> tills = const [],
  List<AllocationRule> rules = const [],
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => Scaffold(body: PlaceUseLine(kind: kind, place: place))),
        GoRoute(path: Routes.tillDrawer, builder: (_, _) => const Text('the drawer')),
      ],
    ),
    overrides: [
      placeUsesProvider.overrideWithValue({PlaceUseKind.till: tillHere, PlaceUseKind.costs: costsHere}),
      planPlacesProvider.overrideWith((ref) async => PlanPlaces([_site, _room])),
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      businessDayProvider.overrideWithValue(DateTime(2026, 6, 15)),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices}),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.counterTillSessions}),
      tillDrawerProvider.overrideWith((ref, _) async => tills),
      allocationRulesProvider.overrideWith((ref, _) async => rules),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the tills of a site are named, one by its name and more by their number, and lead to the drawer', (tester) async {
    const front = DrawerTill(id: '1', name: 'Front counter', active: true, siteId: 's');
    const bar = DrawerTill(id: '2', name: 'Bar', active: true, siteId: 's');
    const old = DrawerTill(id: '3', name: 'Old', active: false, siteId: 's');
    await _pump(tester, PlaceUseKind.till, _site.ref, tills: const [front, bar, old]);
    expect(find.text('2 tills'), findsOneWidget);
    await _pump(tester, PlaceUseKind.till, _room.ref, tills: const [front]);
    expect(find.byType(ListTile), findsNothing, reason: 'where in the site it stands is not known');
    await _pump(tester, PlaceUseKind.till, _site.ref, tills: const [front, old]);
    await tester.tap(find.text('Front counter'));
    await tester.pumpAndSettle();
    expect(find.text('the drawer'), findsOneWidget);
  });

  testWidgets('a till at a selling place is not said to somebody who may not read the storage places', (tester) async {
    const till = DrawerTill(id: '1', name: 'Kiosk', active: true, sellingPlaceId: 'store');
    await _pump(tester, PlaceUseKind.till, _room.ref, tills: const [till]);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('a share of the costs is said without an amount, a rule of the whole site with its name', (tester) async {
    await _pump(tester, PlaceUseKind.costs, _room.ref, rules: [_rule([_site.ref])]);
    expect(find.textContaining('(for Harbour)'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
    await _pump(tester, PlaceUseKind.costs, _room.ref, rules: [_rule([_room.ref]), _rule([_site.ref, _room.ref], category: 'rent')]);
    expect(find.text('2 cost rules'), findsOneWidget);
    for (final gone in [
      _rule([_room.ref], retired: true),
      _rule([_room.ref], to: DateTime(2026, 5, 31)),
      _rule([_room.ref], from: DateTime(2026, 7, 2)),
    ]) {
      await _pump(tester, PlaceUseKind.costs, _room.ref, rules: [gone]);
      expect(find.byType(ListTile), findsNothing);
    }
  });

  test('a new lease covers the place it is recorded from, and a lease that is there keeps its own', () {
    const boardroom = LeasePlace(kind: 'office', id: 'b', name: 'Boardroom');
    expect(LeaseFormFields(null, covers: boardroom).places, [boardroom]);
    final there = PremisesLease(
      id: 'l', revision: 1, supplierId: 's', supplierName: 'S', premises: 'Hall', startsOn: DateTime(2026),
      status: LeaseStatus.draft,
    );
    expect(LeaseFormFields(there, covers: boardroom).places, isEmpty);
  });

  testWidgets('the rentals lead to their page; a rental of the floor is said with its name; a cost rule and a whole site are '
      'filled in', (tester) async {
    await openPlaceDemo(tester, Routes.place('office', 'demo-office-meeting'));
    expect(find.descendant(of: placeUse('rentedOut'), matching: find.textContaining('(for First floor)')), findsOneWidget);
    await pressOnPlace(tester, placeUse('rentedOut'));
    expect(placeAddress(tester), Routes.spaceRental);
    // the boardroom has no lease yet: its form is that of a new one
    await goToPlace(tester, Routes.place('office', 'demo-office-boardroom'));
    expect(placeUse('lease'), findsNothing);
    await pressOnPlace(tester, find.byKey(const ValueKey('place-add-lease')));
    expect(find.byKey(const ValueKey('lease-premises')), findsOneWidget);
    await escapeFromPlace(tester);
    await pressOnPlace(tester, find.byKey(const ValueKey('place-add-costs')));
    expect(
      find.descendant(
        of: find.byType(CostAllocationRuleForm),
        matching: find.byKey(const ValueKey('allocation-weight-office-demo-office-boardroom')),
      ),
      findsOneWidget,
    );
    await escapeFromPlace(tester);
    await goToPlace(tester, Routes.place('site', 'demo-site-studio'));
    await pressOnPlace(tester, find.byKey(const ValueKey('place-add-rental')));
    expect(
      find.descendant(of: find.byType(RentOutPlaceField), matching: find.textContaining('Atelier du Marché')),
      findsWidgets,
    );
  });
}
