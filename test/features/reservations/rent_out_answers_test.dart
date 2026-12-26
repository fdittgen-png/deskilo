// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form that rents a place out answers beside its fields. The price: found, not set for this length (and set from
// here), or not read (and read again) -- three answers, never one in place of another. And a room of a rented floor
// without a lease, or not open to the customer: why it is refused, and the way to the lease or the floor, for whoever may
// change them.
import 'package:deskilo/app/space_rental/place_rate_card.dart';
import 'package:deskilo/app/space_rental/rentable_places.dart';
import 'package:deskilo/app/space_rental/rented_rooms_way.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/room_rental_repository.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/room_level_kind.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/room_rental_providers.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_rent_out.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _business = (id: 'ws-1', name: 'Atelier', timezone: 'UTC', currency: 'EUR', granularity: null, hours: WorkHours.defaults);
const _parking = (kind: RentalPlaceKind.office, id: 'o-parking');
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));

/// Rentals whose quote fails while [down].
class _Rentals extends FakeSpaceRentalRepository {
  _Rentals({super.refuse});

  bool down = false;

  @override
  Future<RentalQuote?> quote(String workspaceId, RentalPlace place, DateTime from, DateTime to, {PriceUnit? unit}) async {
    if (down) throw const PostgrestException(message: 'permission denied for function', code: PgCode.insufficientPrivilege);
    return super.quote(workspaceId, place, from, to, unit: unit);
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// The form for two hours of the parking place, opened by someone holding [rights] over [rentals].
Future<void> _open(
  WidgetTester tester,
  FakeSpaceRentalRepository rentals, {
  Set<WorkspacePermission> rights = const {WorkspacePermission.manageBilling},
}) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        spaceRentalRepositoryProvider.overrideWithValue(rentals),
        roomRentalRepositoryProvider.overrideWithValue(
          FakeRoomRentalRepository(
            levels: const [RoomLevel(id: 'l-1', name: 'Yard', kind: LevelKind.external)],
            rooms: const [RentableRoom(officeId: 'o-parking', name: 'Parking', levelName: 'Yard', rented: false)],
          ),
        ),
        billingCustomersProvider.overrideWith((ref, _) async => const [_lumi]),
        billingCustomersWithOneTimeProvider.overrideWith((ref, _) async => const [_lumi]),
        billingCustomersReadableProvider.overrideWithValue(true),
        rentablePlacesProvider.overrideWith(
          (ref) async => const [(place: _parking, name: 'Parking', path: 'Yard › Parking', parent: null)],
        ),
        enabledFeaturesSyncProvider.overrideWithValue(const {
          WorkspaceFeature.moneyTab,
          WorkspaceFeature.placeBooking,
          WorkspaceFeature.spaceRental,
          WorkspaceFeature.billingCustomers,
          WorkspaceFeature.externalRooms,
        }),
        myPermissionsProvider.overrideWithValue(rights),
        openPlaceRateCardFromApp,
        openRentedRoomsFromApp,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => RentOutTask(
                business: _business,
                place: _parking,
                title: 'Parking',
                startsAt: DateTime.utc(2026, 12, 23, 9),
                endsAt: DateTime.utc(2026, 12, 23, 11),
              ).open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await _frames(tester);
  await tester.tap(_key('open'));
  await _frames(tester);
}

/// Rents the place out to the one customer.
Future<void> _rentOut(WidgetTester tester) async {
  await tester.tap(_key('space-rent-out-customer'));
  await _frames(tester);
  await tester.tap(find.text('Atelier Lumi').last);
  await _frames(tester);
  await tester.tap(_key('space-rent-out-confirm'));
  await _frames(tester);
}

/// The refusal of a room whose lease is not open to the customer, as the server answers it.
Never _notOpen(RentalPlace place, DateTime startsAt, DateTime endsAt) =>
    throw const PostgrestException(
      message: 'that room is not open to you',
      code: DkCode.dkk48,
      details: '{"reason": "not_open_to_customer"}',
    );

/// The refusal of a room of a rented floor without a lease, as the server answers it.
Never _notLeased(RentalPlace place, DateTime startsAt, DateTime endsAt) =>
    throw const PostgrestException(
      message: 'that room is not rented',
      code: DkCode.dkk48,
      details: '{"reason": "not_leased"}',
    );

void main() {
  testWidgets('no price for this length: Set the price opens the prices, and the price saved there is shown', (tester) async {
    await _open(tester, _Rentals());
    expect(find.text(_en.spaceRentalNoFee), findsOneWidget);
    expect(_key('read-failure'), findsNothing);
    await tester.tap(_key('space-rent-out-set-price'));
    await _frames(tester);
    expect(find.byType(PlaceRateCard), findsOneWidget);
    await tester.tap(_key('space-rental-add-line'));
    await _frames(tester);
    await tester.tap(_key('space-rental-line-0-unit'));
    await _frames(tester);
    await tester.tap(find.text(_en.roomOfferUnitHour).last);
    await _frames(tester);
    await tester.enterText(_key('space-rental-line-0-price'), '24');
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    await _frames(tester);
    expect(find.text(_en.spaceRentalAmount('2 × hour · €24.00', '€48.00')), findsOneWidget);
    expect(_key('space-rent-out-set-price'), findsNothing);
  });

  testWidgets('a price that cannot be read is said as that, never as no price; Try again reads it', (tester) async {
    final rentals = _Rentals()..down = true;
    await rentals.setLines('ws-1', _parking, [
      const PriceRuleLine(place: _parking, unit: PriceUnit.hour, priceMinor: 2400),
    ]);
    await _open(tester, rentals);
    expect(_key('read-failure'), findsOneWidget);
    expect(find.text(_en.spaceRentalNoFee), findsNothing);
    expect(_key('space-rent-out-set-price'), findsNothing);
    rentals.down = false;
    await tester.tap(_key('space-rent-out-quote-retry'));
    await _frames(tester);
    expect(find.text(_en.spaceRentalAmount('2 × hour · €24.00', '€48.00')), findsOneWidget);
    expect(_key('read-failure'), findsNothing);
  });

  testWidgets('a room without a lease is refused with its reason; both ways on open the rented rooms', (tester) async {
    await _open(
      tester,
      _Rentals(refuse: _notLeased),
      rights: const {WorkspacePermission.manageBilling, WorkspacePermission.manageSites},
    );
    expect(_key('space-rent-out-record-lease'), findsNothing, reason: 'nothing was refused yet');
    await _rentOut(tester);
    expect(find.text(_en.spaceRentalFloorNotLeased('Parking')), findsOneWidget);
    for (final action in ['space-rent-out-record-lease', 'space-rent-out-own-floor']) {
      await tester.tap(_key(action));
      await _frames(tester);
      expect(_key('room-level-l-1'), findsOneWidget, reason: 'the floor\'s switch');
      expect(_key('room-edit-o-parking'), findsOneWidget, reason: 'the room\'s lease');
      Navigator.of(tester.element(_key('room-level-l-1'))).pop();
      await _frames(tester);
    }
  });

  testWidgets('a room not open to the customer is refused with its reason; one way on opens the rented rooms', (tester) async {
    await _open(
      tester,
      _Rentals(refuse: _notOpen),
      rights: const {WorkspacePermission.manageBilling, WorkspacePermission.manageSites},
    );
    await _rentOut(tester);
    expect(find.text(_en.spaceRentalRoomNotOpen('Parking')), findsOneWidget);
    expect(_key('space-rent-out-record-lease'), findsNothing, reason: 'it has a lease');
    expect(_key('space-rent-out-own-floor'), findsNothing);
    await tester.tap(_key('space-rent-out-open-rooms'));
    await _frames(tester);
    expect(_key('room-edit-o-parking'), findsOneWidget, reason: 'the room\'s lease');
  });

  testWidgets('a server too slow to rent it out says that nothing was saved; one that went away, that it is not known', (tester) async {
    var code = PgCode.queryCanceled;
    await _open(tester, _Rentals(refuse: (_, _, _) => throw PostgrestException(message: 'stopped', code: code)));
    await _rentOut(tester);
    expect(find.text('The server was too slow and stopped. Nothing was saved. Try again.'), findsOneWidget);
    expect(find.text(_en.bookChartRefused), findsNothing);
    code = PgCode.adminShutdown;
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(
      find.text('The server did not answer. We do not know whether it was saved. Look before you try again.'),
      findsOneWidget,
    );
  });

  testWidgets('a rental stopped after an answer that did not come is still not known, never not saved', (tester) async {
    var code = PgCode.adminShutdown;
    await _open(tester, _Rentals(refuse: (_, _, _) => throw PostgrestException(message: 'gone', code: code)));
    await _rentOut(tester);
    expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
    code = PgCode.queryCanceled;
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
    expect(find.text(_en.failureServerTooSlow), findsNothing);
  });

  testWidgets('someone who may not change the rented rooms reads the reason and is offered no way there', (tester) async {
    await _open(tester, _Rentals(refuse: _notLeased));
    await _rentOut(tester);
    expect(find.text(_en.spaceRentalFloorNotLeased('Parking')), findsOneWidget);
    expect(_key('space-rent-out-record-lease'), findsNothing);
    expect(_key('space-rent-out-own-floor'), findsNothing);
  });

  testWidgets('nor when the room is not open to the customer', (tester) async {
    await _open(tester, _Rentals(refuse: _notOpen));
    await _rentOut(tester);
    expect(find.text(_en.spaceRentalRoomNotOpen('Parking')), findsOneWidget);
    expect(_key('space-rent-out-open-rooms'), findsNothing);
  });
}
