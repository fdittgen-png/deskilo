// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A lease and the places, on the Demo's own composition: the lease opens the calendar on one place, the calendar shows only
// what belongs to it, and the page of a place leads back to the lease for whoever may read it.
import 'package:deskilo/app/calendar/places_calendar.dart';
import 'package:deskilo/app/lease_of_place.dart';
import 'package:deskilo/app/lease_places_wiring.dart';
import 'package:deskilo/app/place_page/place_uses_wiring.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart' show DemoSpace;
import 'package:deskilo/core/navigation/place_seams.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/providers/lease_rent_seam.dart';
import 'package:deskilo/features/money/providers/place_calendar_seam.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../helpers/board_finders.dart';
import '../helpers/pump_app.dart';
import '../helpers/screens/desk_calendar.dart';

ScheduleBoard<Reservation> _board(WidgetTester tester) =>
    tester.widget<ScheduleBoard<Reservation>>(find.byType(ScheduleBoard<Reservation>));

String _week(String rest) => '?board=places&view=week&day=${demoToday()}$rest';

/// What the app gives whoever holds [held] while the functions [on] are switched on.
ProviderContainer _app(Set<WorkspacePermission> held, Set<WorkspaceFeature> on) {
  final container = ProviderContainer(
    overrides: [
      ...leasePlacesFromApp,
      ...placeUsesFromApp,
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue(on),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the line about the rent is there for whoever may read the lease and the cost allocation, while both are on', () {
    const rights = {WorkspacePermission.viewFinances, WorkspacePermission.viewAnalytics};
    const on = {WorkspaceFeature.premisesLease, WorkspaceFeature.purchaseAnalytics};
    expect(_app(rights, on).read(leaseRentLineProvider), isNotNull);
    for (final right in rights) {
      expect(_app(rights.difference({right}), on).read(leaseRentLineProvider), isNull, reason: 'without $right');
    }
    for (final feature in on) {
      expect(_app(rights, on.difference({feature})).read(leaseRentLineProvider), isNull, reason: 'without $feature');
    }
    expect(_app({WorkspacePermission.manageLease}, on).read(leaseRentLineProvider), isNull);
  });

  testWidgets('the calendar on one place shows it, what lies in it and what takes it along; the filter comes off', (tester) async {
    await pumpDeskCalendar(tester, query: _week(''));
    final all = _board(tester).resources.length;
    await goTo(tester, '/calendar${_week('&place=office:${DemoSpace.mainRoom}')}');
    final rows = {for (final row in _board(tester).resources) row.id};
    expect(rows, contains(DemoSpace.mainRoom));
    expect(rows.length, allOf(greaterThan(1), lessThan(all)));
    expect(_board(tester).items.every((item) => rows.contains(item.placement.resourceId)), isTrue);
    final chip = find.byKey(const ValueKey('board-filter-place'));
    expect(chip, findsOneWidget);
    expect(locationOf(tester), contains('place=office'));
    await press(tester, find.descendant(of: chip, matching: find.byIcon(Icons.clear)));
    expect(chip, findsNothing);
    expect(_board(tester).resources.length, all);
    expect(locationOf(tester), isNot(contains('place=')));
  });

  testWidgets('an address of a place that is gone opens every place and says so in a line', (tester) async {
    await pumpDeskCalendar(tester, query: _week('&place=office:gone'));
    final line = find.byKey(const ValueKey('calendar-place-gone'));
    expect(line, findsOneWidget);
    expect(_board(tester).resources, isNotEmpty);
    await press(tester, find.descendant(of: line, matching: find.byKey(const ValueKey('inline-banner-action'))));
    expect(line, findsNothing);
    expect(find.byType(PlacesCalendar), findsOneWidget);
  });

  testWidgets('the page of a place names its lease; from there its use leads to the calendar of the place', (tester) async {
    await pumpDeskCalendar(tester);
    await goTo(tester, '/space/office/${DemoSpace.studio}');
    final line = find.byKey(const ValueKey('place-lease'));
    expect(find.descendant(of: line, matching: find.textContaining('4 rue de la Foire')), findsOneWidget);
    expect(find.textContaining('SCI Les Remparts'), findsNothing);
    await press(tester, line);
    await press(tester, find.byKey(const ValueKey('lease-use-demo-lease-premises')));
    // the studio has a week of classes above the way to its calendar
    final calendar = find.byKey(const ValueKey('lease-use-calendar-${DemoSpace.studio}'));
    await tester.ensureVisible(calendar);
    await tester.pumpAndSettle();
    await press(tester, calendar);
    expect(locationOf(tester), allOf(contains('board=places'), contains('view=week'), contains('place=office')));
    expect(find.byKey(const ValueKey('board-filter-place')), findsOneWidget);
    expect(find.byKey(const ValueKey('lease-use-week')), findsNothing, reason: 'the sheets over the page are closed');
  });

  test('either right shows the lease on a place, nothing else does; the calendar is there while places are booked', () {
    const lease = {WorkspaceFeature.premisesLease};
    for (final right in [WorkspacePermission.viewFinances, WorkspacePermission.manageLease]) {
      expect(_app({right}, lease).read(placeUsesProvider).keys, contains(PlaceUseKind.lease));
      expect(_app({right}, const {}).read(placeUsesProvider).keys, isNot(contains(PlaceUseKind.lease)));
    }
    expect(_app(const {WorkspacePermission.manageSites}, lease).read(placeUsesProvider).keys, isNot(contains(PlaceUseKind.lease)));
    expect(_app(const {}, const {WorkspaceFeature.placeBooking}).read(placeCalendarOpenerProvider), isNotNull);
    expect(_app(const {}, lease).read(placeCalendarOpenerProvider), isNull);
  });

  testWidgets('a member sees no trace of the lease on the page of a place', (tester) async {
    final journey = await pumpDeskCalendar(tester);
    journey.root.read(demoSessionControllerProvider.notifier).viewAs(DemoPersona.member);
    await tester.pumpAndSettle();
    await goTo(tester, '/space/office/${DemoSpace.studio}');
    expect(
      find.descendant(of: find.byKey(const ValueKey('place-lease')), matching: find.byType(ListTile)),
      findsNothing,
    );
  });

  test('the lease that covers a place is the one that runs today, with the first of its last days', () {
    const place = (kind: 'office', id: 'o');
    PremisesLease lease({LeaseStatus status = LeaseStatus.active, DateTime? to, DateTime? end}) => PremisesLease(
      id: 'l', revision: 2, supplierId: 's', supplierName: 'S', premises: 'Hall', startsOn: DateTime(2026), status: status,
      effectiveEnd: end, places: [LeasePlace(kind: 'office', id: 'o', from: DateTime(2026), to: to)],
    );
    final today = DateTime(2026, 6, 30);
    expect(leaseCovering([lease()], {place}, today)?.last, isNull);
    expect(leaseCovering([lease()], {place}, today)?.lease.id, 'l');
    expect(leaseCovering([lease(to: today, end: DateTime(2026, 12, 31))], {place}, today)?.last, today);
    expect(leaseCovering([lease(to: DateTime(2026, 6, 29))], {place}, today), isNull);
    expect(leaseCovering([lease(status: LeaseStatus.draft)], {place}, today), isNull);
    expect(leaseCovering([lease()], {(kind: 'office', id: 'other')}, today), isNull);
  });

  testWidgets('a floor that two leases would cover: named for who reads the leases, without them otherwise', (tester) async {
    late BuildContext context;
    await pumpApp(tester, Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));
    PostgrestException refused(String details) => PostgrestException(message: 'x', code: DkCode.dkg11, details: details);
    expect(
      floorMoveRefusalText(context, refused('{"field": "site_id", "reason": "covered"}')),
      allOf(startsWith('Nothing was changed.'), contains('Ask somebody who can read the leases')),
    );
    expect(
      floorMoveRefusalText(
        context,
        refused('{"field": "places", "reason": "covered", "place": {"name": "Loft"}, "lease": {"premises": "Hall B"}, "from": "2031-01-01"}'),
      ),
      allOf(contains('Loft'), contains('Hall B')),
    );
    expect(floorMoveRefusalText(context, refused('{"field": "site", "reason": "is_default"}')), isNull);
    expect(floorMoveRefusalText(context, StateError('x')), isNull);
  });
}
