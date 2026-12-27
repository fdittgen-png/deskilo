// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of rooms and rentals: its two parts, who sees which, the rentals to come, and how a place without a price and a
// parking area read.
import 'package:deskilo/app/open_rights.dart';
import 'package:deskilo/app/route_env.dart';
import 'package:deskilo/app/routes/accounting_book_routes.dart';
import 'package:deskilo/app/space_rental/rentals_to_come.dart';
import 'package:deskilo/app/space_rental/space_rental_screen.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/room_rental_repository.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/room_level_kind.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/room_rental_providers.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';

const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
final _en = AppLocalizationsEn();
Finder _key(String key) => find.byKey(ValueKey(key));

const _rentingOut = {
  WorkspaceFeature.moneyTab, WorkspaceFeature.placeBooking, WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers,
};
const _rentingIn = {WorkspaceFeature.premisesLease, WorkspaceFeature.externalRooms};
const _bothSides = {WorkspacePermission.manageBilling, WorkspacePermission.manageLease, WorkspacePermission.manageSites};

Reservation _booking(String id, int day, {bool rented = true, ReservationStatus status = ReservationStatus.reserved}) =>
    Reservation(
      id: id,
      workspaceId: 'ws-1',
      officeId: 'o-studio',
      memberId: 'c-1',
      startsAt: DateTime.utc(2026, 5, day, 8),
      endsAt: DateTime.utc(2026, 5, day, 10),
      status: status,
      rented: rented,
    );

final _env = Provider<RouteEnv>(RouteEnv.new);

/// The app's own route of the page, opened at [address]; whoever may not open it lands on the money page.
class _App extends ConsumerStatefulWidget {
  const _App(this.address);

  final String address;

  @override
  ConsumerState<_App> createState() => _AppState();
}

class _AppState extends ConsumerState<_App> {
  late final _router = GoRouter(
    initialLocation: widget.address,
    routes: [
      ...accountingBookRoutes(ref.read(_env)),
      GoRoute(path: '/money', builder: (_, _) => const Text('refused')),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    routerConfig: _router,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Set<WorkspaceFeature> features = const {..._rentingOut, ..._rentingIn},
  Set<WorkspacePermission> held = _bothSides,
  RentalPart part = RentalPart.rentOut,
  double width = 1440,
  double textScale = 1,
  String? address,
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final rentals = FakeRentalSeriesRepository();
  await rentals.setLines('ws-1', (kind: RentalPlaceKind.office, id: 'o-studio'), [
    const PriceRuleLine(place: (kind: RentalPlaceKind.office, id: 'o-studio'), unit: PriceUnit.hour, priceMinor: 2400),
  ]);
  final plan = FakeFloorPlanRepository();
  plan.levels.add(const Level(id: 'l-1', workspaceId: 'ws-1', name: 'Ground floor', sortOrder: 0));
  for (final (id, name, kind) in [
    ('o-studio', 'Studio', AreaKind.workspace),
    ('o-yard', 'Yard', AreaKind.parking),
  ]) {
    plan.offices.add(
      Office(
        id: id,
        workspaceId: 'ws-1',
        levelId: 'l-1',
        name: name,
        color: 0,
        bookableAsWhole: true,
        areaKind: kind,
        rect: const GridRect(x: 0, y: 0, w: 4, h: 4),
      ),
    );
  }
  final bookings = FakeReservationRepository();
  bookings.reservations.addAll([
    _booking('r-late', 27),
    _booking('r-soon', 20),
    _booking('r-member', 21, rented: false),
    _booking('r-cancelled', 22, status: ReservationStatus.cancelled),
    _booking('r-past', 5),
  ]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
          floorPlan: plan,
          reservations: bookings,
          clock: FixedClock(DateTime.utc(2026, 5, 13, 8)),
        ),
        spaceRentalRepositoryProvider.overrideWithValue(rentals),
        cancelledRentalsOnInvoiceProvider.overrideWith((_, _) async => const []),
        billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()..seed('ws-1', _lumi)),
        roomRentalRepositoryProvider.overrideWithValue(
          FakeRoomRentalRepository(
            levels: const [RoomLevel(id: 'l-1', name: 'Ground floor', kind: LevelKind.external)],
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue(held),
        openRightsProvider.overrideWithValue((business: true, whole: true, error: null)),
      ],
      child: address != null
          ? _App(address)
          : MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: SpaceRentalScreen(part: part),
            ),
    ),
  );
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  for (final (width, scale) in [(390.0, 2.0), (768.0, 2.0), (1440.0, 2.0), (1440.0, 1.0)]) {
    testWidgets('both parts stand at ${width.round()} px, text $scale', (tester) async {
      await _pump(tester, width: width, textScale: scale);
      expect(find.text(_en.spaceRentalPageTitle), findsOneWidget);
      expect(_key('rental-switch'), findsOneWidget);
      expect(_key('business-rental-start'), findsOneWidget);
      expect(find.text(_en.spaceRentalToCome), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _pump(tester, width: width, textScale: scale, part: RentalPart.fromOthers);
      expect(_key('business-rental-tenant'), findsOneWidget);
      expect(find.descendant(of: _key('rented-floors'), matching: find.text('Ground floor')), findsOneWidget);
      expect(_key('business-rental-start'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the rentals to come are the rented ones, the next first', (tester) async {
    await _pump(tester);
    expect(_key('rental-to-come-r-soon'), findsOneWidget);
    expect(
      tester.getTopLeft(_key('rental-to-come-r-soon')).dy,
      lessThan(tester.getTopLeft(_key('rental-to-come-r-late')).dy),
    );
    for (final other in ['r-member', 'r-cancelled', 'r-past']) {
      expect(_key('rental-to-come-$other'), findsNothing);
    }
    expect(find.text('Atelier Lumi'), findsNWidgets(2));
  });

  testWidgets('a place without a price has a dash, a parking area says so, and the column is Place', (tester) async {
    await _pump(tester);
    expect(find.text('Ground floor › Yard · Parking'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text(_en.spaceRentalPlaceColumn.toUpperCase()), findsNWidgets(2));
  });

  testWidgets('whoever only keeps the lease gets the part We rent and nothing of the other', (tester) async {
    await _pump(tester, held: {WorkspacePermission.manageLease});
    expect(_key('rental-switch'), findsNothing);
    expect(_key('business-rental-tenant'), findsOneWidget);
    expect(_key('rented-floors'), findsNothing);
    expect(find.text(_en.spaceRentalToCome), findsNothing);
    expect(find.text(_en.spaceRentalPlacesAndPrices), findsNothing);
  });

  testWidgets('whoever only prices the places gets the part We rent out, also from the other address', (tester) async {
    await _pump(tester, held: {WorkspacePermission.manageBilling}, part: RentalPart.fromOthers);
    expect(_key('rental-switch'), findsNothing);
    expect(_key('business-rental-start'), findsOneWidget);
    expect(_key('business-rental-tenant'), findsNothing);
  });

  testWidgets('a part whose features are off is not there', (tester) async {
    await _pump(tester, features: _rentingOut);
    expect(_key('rental-switch'), findsNothing);
    expect(_key('business-rental-start'), findsOneWidget);
  });

  testWidgets('the address opens for whoever keeps the lease, at their part, and for nobody without a part', (tester) async {
    await _pump(tester, held: {WorkspacePermission.manageLease}, address: '/money/space-rental?mode=rent');
    expect(_key('business-rental-tenant'), findsOneWidget);
    expect(_key('business-rental-start'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, held: {WorkspacePermission.issueInvoices}, address: '/money/space-rental');
    expect(find.text('refused'), findsOneWidget);
  });

  testWidgets('the switch goes from one part to the other', (tester) async {
    await _pump(tester, address: '/money/space-rental?mode=rent');
    expect(_key('business-rental-start'), findsOneWidget);
    await tester.tap(find.text(_en.spaceRentalWeRent));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_key('business-rental-tenant'), findsOneWidget);
  });

  test('the older address of renting out still arrives there', () {
    expect(rentalPartOf(Uri.parse('/money/space-rental?mode=rent')), RentalPart.rentOut);
    expect(rentalPartOf(Uri.parse('/money/space-rental')), RentalPart.rentOut);
    expect(rentalPartOf(Uri.parse(RentalPart.fromOthers.path)), RentalPart.fromOthers);
  });
}
