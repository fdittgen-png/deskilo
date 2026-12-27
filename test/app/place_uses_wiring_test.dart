// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who is given which line, form and next booking of the page of a place: each needs its function and the right of the page
// behind it, and is gone without either.
import 'package:deskilo/app/place_page/place_reach.dart';
import 'package:deskilo/app/place_page/place_uses_wiring.dart';
import 'package:deskilo/core/navigation/place_seams.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _F = WorkspaceFeature;
typedef _P = WorkspacePermission;

/// What the app gives whoever holds [held] while the functions [on] are switched on.
ProviderContainer _app(Set<_P> held, Set<_F> on) {
  final container = ProviderContainer(
    overrides: [
      ...placeUsesFromApp,
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue(on),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// Each line with its functions and its rights: any one of the sets of rights is enough.
const _lines = <PlaceUseKind, (Set<_F>, List<Set<_P>>)>{
  PlaceUseKind.booked: ({_F.placeBooking, _F.calendarTab}, [{_P.viewCalendar}]),
  PlaceUseKind.classes: ({_F.sessions}, [{_P.manageServices}]),
  PlaceUseKind.rentedOut: ({_F.spaceRental, _F.placeBooking, _F.moneyTab}, [{_P.manageBilling}]),
  PlaceUseKind.goods: ({_F.stockManagement}, [{_P.viewStock}, {_P.manageStock}]),
  PlaceUseKind.till: ({_F.counterTillSessions}, [{_P.issueInvoices}, {_P.viewFinances}]),
  PlaceUseKind.lease: ({_F.premisesLease}, [{_P.viewFinances}, {_P.manageLease}]),
  PlaceUseKind.costs: ({_F.purchaseAnalytics}, [{_P.viewFinances, _P.viewAnalytics, _P.manageBilling}]),
};

PlanPlace _place(PlaceKind kind, String id, {PlaceRef? parent}) =>
    PlanPlace(kind: kind, id: id, name: id, path: id, parent: parent);

void main() {
  for (final MapEntry(key: kind, value: (functions, rights)) in _lines.entries) {
    test('the line ${kind.name} is there with its functions and a right, and gone without either', () {
      for (final right in rights) {
        expect(_app(right, functions).read(placeUsesProvider).keys, [kind], reason: '$right');
        for (final one in right) {
          expect(_app(right.difference({one}), functions).read(placeUsesProvider), isEmpty, reason: 'without $one');
        }
        for (final one in functions) {
          expect(_app(right, functions.difference({one})).read(placeUsesProvider), isEmpty, reason: 'without $one');
        }
      }
      final others = _P.values.toSet().difference({for (final right in rights) ...right});
      expect(_app(others, functions).read(placeUsesProvider).keys, isNot(contains(kind)), reason: 'every other right');
    });
  }

  test('a form is offered to whoever may save it: looking at the goods or the leases is not enough', () {
    List<String> offered(Set<_P> held) =>
        [for (final add in _app(held, _F.values.toSet()).read(placeUseAddsProvider)) add.name];
    expect(offered(const {_P.viewStock, _P.viewFinances, _P.viewAnalytics, _P.viewCalendar}), isEmpty);
    expect(offered(const {_P.manageStock}), ['goods']);
    expect(offered(const {_P.manageLease}), ['lease']);
    expect(offered(const {_P.manageServices}), ['classes']);
    expect(offered(_P.values.toSet()), ['classes', 'rental', 'goods', 'lease', 'costs']);
    expect(_app(_P.values.toSet(), const {}).read(placeUseAddsProvider), isEmpty);
  });

  test('what is next is read by whoever sees the bookings on the plan or in the calendar, and by nobody else', () {
    List<String> read(Set<_P> held, Set<_F> on) =>
        [for (final source in _app(held, on).read(placeNextSourcesProvider)) source.name];
    const both = {_F.placeBooking, _F.sessions};
    expect(read(const {_P.makeReservations}, both), ['bookings', 'classes']);
    expect(read(const {_P.makeReservations}, const {_F.placeBooking}), ['bookings']);
    expect(read(const {_P.viewCalendar}, both), isEmpty, reason: 'without the calendar');
    expect(read(const {_P.viewCalendar}, {...both, _F.calendarTab}), ['bookings', 'classes']);
    expect(read(const {_P.manageStock}, both), isEmpty);
  });

  test('a place counts what is made for it, in it and around it, and names only what is around', () {
    final floor = _place(PlaceKind.level, 'floor'), other = _place(PlaceKind.level, 'other');
    final room = _place(PlaceKind.office, 'room', parent: floor.ref);
    final table = _place(PlaceKind.desk, 'table', parent: room.ref);
    final reach = PlaceReach(PlanPlaces([floor, room, table, other]), room);
    expect([for (final id in ['floor', 'room', 'table', 'other']) reach.meets(id)], [true, true, true, false]);
    expect([for (final id in ['floor', 'room', 'table', 'other']) reach.holds(id)], [false, true, true, false]);
    expect(reach.around(['floor']), same(floor));
    expect(reach.around(['floor', 'table']), isNull, reason: 'one lies in the room itself');
    expect(reach.meets(null), isFalse);
  });
}
