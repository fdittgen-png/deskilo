// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A room hired for a practitioner's own clients. They read its price in the sheet before they confirm, are asked again
// when it changed meanwhile, and are refused in words without a price. The reservation then says the price kept with it to
// them and to finance; whoever only manages the services reads that one applies, anyone else reads nothing. Before
// cancelling they read what it costs: nothing, a share with its amount, or nothing because the business set the time. A
// practitioner who reads no roster does all of it from their own page, where a notice leads too. On a phone (390) and at
// the desk (1440).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_hire.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_hire.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'emil');
const RoomCaller _ada = (manages: true, reserves: false, practitionerId: null);

const _emilHolds = {WorkspacePermission.reserveRooms};
const _manager = {WorkspacePermission.viewRoster, WorkspacePermission.manageServices};
const _owner = {..._manager, WorkspacePermission.viewFinances};

final _berlin = workspaceLocationOf('Europe/Berlin');

/// Tomorrow at [hour] on the business's clock.
DateTime _tomorrow(int hour) {
  final today = tz.TZDateTime.from(kTestNow, _berlin);
  return tz.TZDateTime(_berlin, today.year, today.month, today.day + 1, hour);
}

/// A business that hires the Treatment room out at 18.00 an hour and owes a practitioner who cancels late half of it.
class _Business {
  _Business(this.caller, {bool finance = false, int cancelHours = 0, bool byBusiness = false, bool reserved = false}) {
    final store = RoomHireStore(customers: {'emil': 'member-kessler'});
    if (reserved) {
      store.prices['r'] = [
        RoomHireTerms(
          unit: PriceUnit.hour,
          mode: PriceLineMode.perUnit,
          units: 3,
          unitPriceMinor: 1800,
          amountMinor: 5400,
          currency: 'EUR',
          cancelUntil: byBusiness ? _tomorrow(9) : _tomorrow(9).subtract(Duration(hours: cancelHours)),
          lateSharePercent: 50,
        ),
      ];
    }
    port = InMemorySessionRoomHire(
      reservations: InMemorySessionRoomReservations(
        rooms: (_) async => const [SessionRoom(id: 't', name: 'Treatment room', kind: 'Treatment')],
        practitioners: (_) async => {'emil': 'Emil Brandt'},
        caller: (_) => caller,
        now: () => kTestNow,
        wall: (at) => tz.TZDateTime.from(at, _berlin),
        rules: (_) => RoomReserveRules(ownWork: true, cancelHours: cancelHours),
        cancelsLate: (held) => port.hires(held),
        seed: (_) => [
          if (reserved)
            (
              workspaceId: 'ws-1',
              roomId: 't',
              details: RoomHoldDetails(
                reservationId: 'r',
                state: RoomReservationState.reserved,
                purpose: RoomPurpose.ownWork,
                startsAt: _tomorrow(9),
                endsAt: _tomorrow(12),
                practitionerId: 'emil',
                practitioner: 'Emil Brandt',
                madeBy: RoomActor(name: 'Ada Okafor', business: byBusiness),
              ),
            ),
        ],
      ),
      store: store,
      caller: (_) => caller,
      finance: (_) => finance,
      lines: (_) async => lines,
      rules: (_) =>
          (currency: 'EUR', lateSharePercent: 50, cancelHours: cancelHours, location: _berlin, hasService: true),
      now: () => kTestNow,
    );
  }

  final RoomCaller caller;
  late final InMemorySessionRoomHire port;
  List<PriceRuleLine> lines = [_hourly(1800)];

  Iterable<KeptRoomReservation> get kept => port.reservations.store.kept;
}

/// The Treatment room at [minor] an hour.
PriceRuleLine _hourly(int minor) => PriceRuleLine(
  place: (kind: RentalPlaceKind.sessionRoom, id: 't'),
  unit: PriceUnit.hour,
  priceMinor: minor,
);

/// The app at [route], for whoever holds [permissions].
Future<void> _pump(
  WidgetTester tester,
  _Business business, {
  Size size = _phone,
  Set<WorkspacePermission> permissions = _emilHolds,
  String route = Routes.sessionMyRooms,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(
        // who only reserves rooms may not open the plan, and its notice would lie over the answers read here
        opensOnPlan: false,
        sessionRoomReservations: business.port,
        sessionResources: InMemorySessionResources(offered: (_, _) async => true, practitioners: const {
          'ws-1': [SessionPractitioner(id: 'emil', displayName: 'Emil Brandt')],
        }),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(permissions),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
  if (route != Routes.sessionMyRooms && route != Routes.sessionRoster) return;
  final day = _tomorrow(9);
  await _tap(tester, route == Routes.sessionRoster ? _key('roster-next-day') : _key('calendar-week-${day.year}-${day.month}-${day.day}'));
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// [words] inside the widget with the key [k].
Finder _in(String k, String words) => find.descendant(of: _key(k), matching: find.textContaining(words));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The sheet with the own clients and the Treatment room chosen.
Future<void> _fill(WidgetTester tester) async {
  await _tap(tester, _key('room-reserve-open'));
  await _tap(tester, _key('room-reserve-purpose-own_work'));
  await _tap(tester, _key('room-reserve-room-t'));
}

/// Opens the reservation there is, up to the question whether to cancel it.
Future<void> _askCancel(WidgetTester tester) async {
  await _tap(tester, find.textContaining('Treatment room ·'));
  await _tap(tester, _key('room-hold-cancel'));
}

void main() {
  for (final size in [_phone, _desk]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('a practitioner reads the price before confirming, and finds it in the reservation', (tester) async {
        final business = _Business(_emil);
        await _pump(tester, business, size: size);
        expect(_key('my-rooms-none'), findsOneWidget);
        await _fill(tester);
        expect(_in('room-hire-price', 'Price: €18.00'), findsOneWidget);
        expect(_in('room-hire-price', '1 × €18.00 (hour)'), findsOneWidget);
        expect(_in('room-hire-price', 'Cancelling is free'), findsOneWidget);
        await _tap(tester, _key('room-reserve-submit'));
        expect(business.kept, hasLength(1));

        await _tap(tester, find.textContaining('Treatment room ·'));
        expect(_in('room-hold-price', 'Price: €18.00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('who sees the finances reads the price kept with it', (tester) async {
        await _pump(tester, _Business(_ada, finance: true, reserved: true),
            size: size, permissions: _owner, route: Routes.sessionRoster);
        await _tap(tester, find.textContaining('Treatment room ·'));
        expect(_in('room-hold-price', 'Price: €54.00'), findsOneWidget);
        expect(_in('room-hold-price', '3 × €18.00 (hour)'), findsOneWidget);
      });

      testWidgets('who manages the services without the finances reads that a price applies, never which', (tester) async {
        await _pump(tester, _Business(_ada, reserved: true), size: size, permissions: _manager, route: Routes.sessionRoster);
        await _tap(tester, find.textContaining('Treatment room ·'));
        expect(_in('room-hold-price', 'A price applies'), findsOneWidget);
        expect(find.textContaining('€'), findsNothing);
        await _tap(tester, _key('room-hold-cancel'));
        expect(_in('room-hold-cancel-ask', 'The practitioner pays nothing'), findsOneWidget);
      });

      testWidgets('cancelling late says its amount before and after', (tester) async {
        final business = _Business(_emil, cancelHours: 200, reserved: true);
        await _pump(tester, business, size: size);
        await _askCancel(tester);
        expect(_in('room-hold-cancel-ask', 'Cancelling now costs €27.00'), findsOneWidget);
        await _tap(tester, _key('room-hold-cancel-confirm'));
        expect(find.textContaining('€27.00 is charged for cancelling late'), findsOneWidget);
        expect(business.port.store.charges['r']!.amountMinor, 2700);
      });
    });
  }

  testWidgets('without a price the refusal says so, and nothing is sent', (tester) async {
    final business = _Business(_emil)..lines = [];
    await _pump(tester, business);
    await _fill(tester);
    expect(find.textContaining('No hire price is set for this room'), findsOneWidget);
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.textContaining('nothing was sent'), findsOneWidget);
    expect(business.kept, isEmpty);
  });

  testWidgets('a price that changed while the sheet stood open is read before anything is reserved', (tester) async {
    final business = _Business(_emil);
    await _pump(tester, business);
    await _fill(tester);
    business.lines = [_hourly(2500)];
    await _tap(tester, _key('room-reserve-submit'));
    expect(find.textContaining('The price has changed'), findsOneWidget);
    expect(_in('room-hire-price', 'Price: €25.00'), findsOneWidget);
    expect(business.kept, isEmpty);
    await _tap(tester, _key('room-reserve-submit'));
    expect(business.kept, hasLength(1));
    expect(business.port.store.prices.values.single.single.amountMinor, 2500);
  });

  testWidgets('what the business set is cancelled for nothing, and the reason is said', (tester) async {
    final business = _Business(_emil, cancelHours: 200, reserved: true, byBusiness: true);
    await _pump(tester, business);
    await _askCancel(tester);
    expect(tester.widget<Text>(_key('room-cancel-cost')).data, contains('because the business set this time'));
    await _tap(tester, _key('room-hold-cancel-confirm'));
    expect(business.port.store.charges, isEmpty);
    expect(_key('my-rooms-none'), findsOneWidget);
  });

  testWidgets('a notice opens its reservation on the reader\'s own page', (tester) async {
    await _pump(tester, _Business(_emil, reserved: true), route: Routes.sessionMyRoomsOn('r', _tomorrow(9)));
    expect(_key('room-hold-sheet'), findsOneWidget);
    expect(_in('room-hold-price', 'Price: €54.00'), findsOneWidget);
  });

  testWidgets('a notice about a reservation that is gone says so', (tester) async {
    await _pump(tester, _Business(_emil), route: Routes.sessionMyRoomsOn('r', _tomorrow(9)));
    expect(_key('room-hold-sheet'), findsNothing);
    expect(_key('my-rooms-gone'), findsOneWidget);
  });
}
