// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hire of a room finished by whoever issues invoices, in the details of the reservation: they choose the customer who
// pays, with neither the services nor the finances in their hands. Nothing of it is shown without that right. On a phone
// (390) and at the desk (1440).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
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

/// Emil rents the room and issues the invoices of the business: of its reservations he opens his own.
const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'emil');

/// Ada manages the services: she opens every reservation.
const RoomCaller _ada = (manages: true, reserves: false, practitionerId: null);

const _invoices = {WorkspacePermission.issueInvoices};
const _manages = {WorkspacePermission.viewRoster, WorkspacePermission.manageServices};

final _berlin = workspaceLocationOf('Europe/Berlin');

/// The day [days] from today at [hour] on the business's clock.
DateTime _day(int days, int hour) {
  final today = tz.TZDateTime.from(kTestNow, _berlin);
  return tz.TZDateTime(_berlin, today.year, today.month, today.day + days, hour);
}

/// A business whose Treatment room Emil had for three hours at 18.00, [days] from today.
class _Business {
  _Business(this.caller, {int days = -1, bool finance = false, Map<String, String> customers = const {}})
    : startsAt = _day(days, 9),
      store = RoomHireStore(customers: customers) {
    store.prices['r'] = [
      RoomHireTerms(
        unit: PriceUnit.hour,
        mode: PriceLineMode.perUnit,
        units: 3,
        unitPriceMinor: 1800,
        amountMinor: 5400,
        currency: 'EUR',
        cancelUntil: startsAt,
        lateSharePercent: 50,
      ),
    ];
    port = InMemorySessionRoomHire(
      reservations: InMemorySessionRoomReservations(
        rooms: (_) async => const [SessionRoom(id: 't', name: 'Treatment room', kind: 'Treatment')],
        practitioners: (_) async => {'emil': 'Emil Brandt'},
        caller: (_) => caller,
        now: () => kTestNow,
        wall: (at) => tz.TZDateTime.from(at, _berlin),
        rules: (_) => const RoomReserveRules(ownWork: true),
        seed: (_) => [
          (
            workspaceId: 'ws-1',
            roomId: 't',
            details: RoomHoldDetails(
              reservationId: 'r',
              state: RoomReservationState.reserved,
              purpose: RoomPurpose.ownWork,
              startsAt: startsAt,
              endsAt: startsAt.add(const Duration(hours: 3)),
              practitionerId: 'emil',
              practitioner: 'Emil Brandt',
            ),
          ),
        ],
      ),
      store: store,
      caller: (_) => caller,
      finance: (_) => finance,
      lines: (_) async => const [],
      rules: (_) => (currency: currency, lateSharePercent: 50, cancelHours: 0, location: _berlin, hasService: hasService),
      now: () => kTestNow,
    );
  }

  final RoomCaller caller;
  final DateTime startsAt;
  final RoomHireStore store;
  late final InMemorySessionRoomHire port;

  /// What the business invoices in now, and whether it has chosen the service room hire is invoiced as.
  String currency = 'EUR';
  bool hasService = true;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The reservation of [business] open before whoever holds [permissions]: Emil on his own page, Ada on the roster.
Future<void> _open(WidgetTester tester, _Business business, Size size, Set<WorkspacePermission> permissions) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(
        sessionRoomReservations: business.port,
        sessionResources: InMemorySessionResources(offered: (_, _) async => true, practitioners: const {
          'ws-1': [SessionPractitioner(id: 'emil', displayName: 'Emil Brandt')],
        }),
      ),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()
        ..seed('ws-1', const BillingParty(subjectId: 'c-yoga', revision: 1, draft: BillingPartyDraft(company: 'Brandt Yoga')))),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(permissions),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  final own = business.caller.practitionerId != null;
  final day = business.startsAt.toIso8601String().substring(0, 10);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first))
      .push(own ? Routes.sessionMyRoomsOn('r', business.startsAt) : '${Routes.sessionRoster}?day=$day'));
  await tester.pumpAndSettle();
  if (!own) await _tap(tester, find.textContaining('Treatment room ·'));
  expect(_key('room-hold-sheet'), findsOneWidget);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('who issues invoices and nothing else chooses who pays, in the reservation', (tester) async {
        final business = _Business(_emil);
        await _open(tester, business, size, _invoices);
        expect(find.textContaining('No customer yet'), findsOneWidget);
        await _tap(tester, _key('room-hire-customer-choose'));
        await _tap(tester, _key('room-hire-customer-field'));
        await _tap(tester, _key('room-hire-customer-c-yoga').last);
        await _tap(tester, _key('room-hire-customer-save'));
        expect(business.store.customers, {'emil': 'c-yoga'});
        expect(tester.widget<Text>(_key('room-hire-customer-state')).data, 'Brandt Yoga');
        expect(tester.takeException(), isNull);
      });

      testWidgets('without the right nothing of the invoice is offered', (tester) async {
        await _open(tester, _Business(_ada, finance: true), size, {..._manages, WorkspacePermission.viewFinances});
        expect(find.textContaining('Price: €54.00'), findsOneWidget);
        expect(_key('room-hire-customer-emil'), findsNothing);
        expect(_key('room-hold-invoice-now'), findsNothing);
      });
    });
  }
}
